# ARCHITECTURE — Arquitectura de LIBERTY

> Este documento define el mapa y las reglas. La especificación de cada subsistema vive en [SYSTEMS.md](SYSTEMS.md). Las decisiones con alternativas viven en [DECISIONS.md](DECISIONS.md).

## 1. Principios rectores

1. **La simulación no conoce la presentación.** Render, audio y HUD leen estado; nunca lo modifican.
2. **Las dependencias apuntan hacia abajo.** `core ← engine ← game`. Ninguna capa inferior incluye cabeceras de una superior.
3. **La comunicación entre subsistemas es por interfaces y eventos**, no por acceso directo al estado interno.
4. **Nada de asignaciones dinámicas en el camino caliente.** Memoria por arenas, pools y handles.
5. **Todo lo medible se mide.** Presupuestos en [PERFORMANCE.md](PERFORMANCE.md).

## 2. Capas

| Capa | Responsabilidad | Ejemplos | No debe |
|---|---|---|---|
| A. Plataforma | Abstraer OS, ventana, entrada, ficheros, hilos, tiempo de alta resolución | SDL3, CRT, filesystem | Contener lógica de juego |
| B. Núcleo | Tiempo, scheduler, jobs, memoria, recursos, eventos, telemetría | Job system, pools, event bus, Tracy | Conocer entidades o reglas |
| C. Mundo | Entidades, componentes, partición espacial, streaming | ECS, grid, celdas | Renderizar ni decidir reglas |
| D. Simulación | Física, navegación, vehículos, animación, IA, tráfico | Jolt + capas propias | Mostrar nada |
| E. Reglas de juego | Delitos, testigos, policía, misiones, interacción | Wanted level, mission runtime | Tocar memoria o render |
| F. Presentación | Render, audio, cámara, HUD | Renderer, mixer, ImGui | Escribir estado de simulación |
| G. Herramientas | Editor, visores, captura, profiling | ImGui, Tracy | Enviarse al build de release |

## 3. Grafo de dependencias

```mermaid
graph TD
  A[A. Plataforma] --> B[B. Núcleo]
  B --> C[C. Mundo]
  C --> D[D. Simulación]
  D --> E[E. Reglas de juego]
  C --> F[F. Presentación]
  D --> F
  E --> F
  B --> G[G. Herramientas]
  C --> G
  D --> G
  E --> G

  subgraph Redes de eventos
    EV[Bús de eventos]
  end
  D -.eventos.-> EV
  E -.eventos.-> EV
  C -.eventos.-> EV
```

Reglas de las aristas:
- `B → C`: el mundo usa jobs, pools y handles; nunca al revés.
- `C → D`: la simulación consulta el registro de entidades y la partición espacial.
- `D → E`: las reglas observan eventos y estado de simulación; la simulación no conoce delitos.
- `C/D/E → F`: la presentación lee un snapshot interpolado; no escribe.
- El bus de eventos es **unidireccional en la práctica**: los productores no conocen a los consumidores.

## 4. Ciclo de ejecución

### 4.1 Modelo temporal

- Paso fijo de simulación: **dt = 1/60 s** (16.667 ms).
- Acumulador con tope de pasos (máx. 4) para evitar el *spiral of death*.
- Render a tasa variable con **interpolación** entre los dos últimos estados de simulación (`alpha`).
- El sistema tiene un modo opcional `--fixed-render` a 60 Hz para pruebas de determinismo y comparación de capturas.

### 4.2 Pseudocódigo del bucle principal

> **PSEUDOCÓDIGO** — no es código compilable.

```
loop:
    frameStart = clock.now()

    intent = sampleInput()                     // intención, no acción
    accumulate(frameStart - lastFrame)
    steps = 0

    while accumulator >= STEP and steps < MAX_STEPS:
        savePreviousState()                    // para interpolación
        stepSimulation(STEP, intent)
        accumulator -= STEP
        steps++

    alpha = accumulator / STEP
    snapshot = interpolate(prevState, currentState, alpha)

    extractRenderList(snapshot, camera)
    render(snapshot)
    audio.update(snapshot, alpha)
    hud.update(snapshot)

    frameStats.record(clock.now() - frameStart)
```

### 4.3 Orden dentro de un paso

1. Aplicar comandos/órdenes (vehículos, personajes, misiones).
2. Física de cuerpos rígidos (Jolt), contactos y CCD.
3. Controladores de personaje y ragdoll activo.
4. Animación (post-física: consume el estado físico del esqueleto).
5. IA: percepción (muestreo escalonado) y decisión (escalonada por id).
6. Tráfico y semáforos.
7. Solicitudes de streaming (despacho asíncrono; nunca bloquea el paso).
8. Vaciar la cola de eventos en orden determinista.
9. Commit del estado (push para interpolación).

Por qué este orden: la animación necesita la física del mismo paso; la IA decide con el mundo ya resuelto; los eventos se emiten cuando el estado es consistente.

### 4.4 Diagrama temporal

```mermaid
sequenceDiagram
  participant Main
  participant Jobs
  participant Phys as Jolt
  participant AI
  participant Stream
  participant Render
  Main->>Main: Input + acumulador
  loop Por cada paso fijo
    Main->>Jobs: Fase simulación (barrera)
    Jobs->>Phys: Paso físico
    Jobs->>AI: Percepción/decidencias escalonadas
    Jobs-->>Main: Barrera
    Main->>Main: Eventos + commit
  end
  Main->>Render: Snapshot interpolado
  Main->>Stream: Solicitudes de carga (async)
  Stream-->>Main: Recursos listos (siguiente frame)
```

## 5. Modelo de hilos

| Hilo | Función | Comunicación |
|---|---|---|
| Principal | Orquesta, entrada, simulación de mando, commit | Dueño del estado |
| Pool de workers (N−1) | Jobs por fase con barreras | Robo de trabajo; sin escrituras no deterministas |
| Streaming I/O (dedicado + pool) | Lectura de disco, descompresión | Cola de recursos; entrega por handles |
| Audio | Mezcla y espacialización | Ring buffer lock-free de comandos |
| Render (opcional) | Extracción y envío | Doble buffer de listas de dibujo |

Regla de determinismo: dentro de una fase, las escrituras concurrentes se evitan por diseño (partición por entidad/celda) o se resuelven por *merge* ordenado. La simulación nunca lee el reloj de pared.

## 6. Memoria y recursos

- **Arenas** por fase de vida: frame, mundo, nivel.
- **Pools** por tipo de objeto (entidades, cuerpos, contactos, comandos de audio).
- **Handles con contador de generación** para recursos y entidades; un handle obsoleto se detecta, no se usa.
- Presupuestos por categoría (malla, textura, animación, audio, colisión) revisados en [PERFORMANCE.md](PERFORMANCE.md).
- Detección de fugas: contadores por categoría + volcado en Tracy al cerrar escena.

## 7. Entidades y componentes

- ECS sobre **EnTT**, con componentes propios y almacenamiento determinista donde se requiera iteración ordenada.
- Componentes iniciales: `Transform`, `Velocity`, `Renderable`, `Collider`, `RigidBody`, `Vehicle`, `Pedestrian`, `NavigationAgent`, `Animation`, `Health`, `Damage`, `Perception`, `Memory`, `Interaction`, `ScriptTag`.
- Entidades especiales (jugador, vehículos de misión) siguen siendo entidades con componentes extra, no jerarquías de clases.
- Sistemas = funciones que iteran vistas; sin estado global mutable oculto.

Por qué ECS: el brief exige escalar a cientos de entidades heterogéneas sin tocar el núcleo; la herencia produciría una jerarquía frágil. Dónde **no** se usa ECS: subsistemas con identidad propia y ciclo de vida complejo (renderer, mixer, streaming) son servicios con interfaces.

## 8. Partición espacial

| Contenido | Estructura | Motivo |
|---|---|---|
| Entidades dinámicas (vehículos, peatones, objetos) | **Grid uniforme** de celdas 100 m con listas por celda | Inserción/eliminación O(1), consultas por vecindad baratas, ideal para multitudes |
| Geometría estática (edificios, calzada) | **BVH estático** construido al cargar la celda | Raycasts de cámara, línea de visión, colisión |
| Mundo para streaming | **Rejilla de celdas de 128 m** con anillos de carga | Hysteresis, prioridades y presupuesto de memoria |
| Culling de render | Frustum + oclusión por software sobre BVH de celda | Evita draw calls ocultas |

## 9. Eventos

- Cola tipada por frame con orden determinista (secuencia de emisión).
- Categorías: inmediatos, retrasados (timestamp de simulación), persistentes (estado consultable, p. ej. wanted level).
- Los consumidores se suscriben por tipo; el productor no conoce suscriptores.
- Visor de eventos en ImGui (Módulo 09): qué se emitió, quién lo recibió, en qué paso.

## 10. Streaming (resumen)

Detalle completo en SYSTEMS.md §13.

- Celdas de 128 m, anillos: activo (simulación completa), preload (recursos), inactivo (descarga con hysteresis del 10 %).
- Prioridad = f(distancia, dirección de movimiento, velocidad, visibilidad estimada).
- Presupuesto por frame en ms; las cargas se cancelan si dejan de ser relevantes.
- Las entidades se crean/destruyen **solo** a través del mundo, al completarse la carga.

## 11. Interfases clave

| Interfaz | Provee | Consume | Dirección |
|---|---|---|---|
| `IWorld` | Consultas de entidades, celdas, raycasts | Simulación, reglas, presentación | Hacia abajo |
| `IPhysicsWorld` | Paso, cuerpos, contactos, raycasts | Vehículos, personajes, cámara | Hacia abajo |
| `IStreaming` | Solicitudes y handles de recursos | Mundo, render, audio | Hacia abajo |
| `IAudioSystem` | Comandos de reproducción, buses | Simulación, reglas | Hacia abajo |
| `IRenderer` | Listas de dibujo, cámara | Bucle principal | Hacia abajo |

## 12. Preguntas abiertas

- Política exacta de LOD de simulación (Módulo 48): umbrales por distancia y por visibilidad.
- Modelo de daño de vehículos: zonas vs. malla deformable aproximada.
- Serialización: formato binario con versión y checksum (decidir en P6).
- Nivel de paralelismo por defecto en equipos de 4 núcleos.

Estas preguntas se resuelven en su fase, con un ADR propio.

## 13. Implementación de subsistemas: paso de física

### Principio fundamental
Cada subsistema que participa en la simulación debe llamar exactamente **una vez** a `world_.step(dt)` por tick del bucle principal. Esto garantiza:
- **Consistencia temporal**: todos los sistemas leen un estado consistente al inicio y escriben antes del commit final.
- **Determinismo**: evita múltiples pasos de física que causarían desincronización entre sistemas.
- **Barreras implícitas claras**: cada subsistema sabe cuando ha completado su fase de simulación.

### Estado real de implementación

#### `TrafficFleet::update()` (game/src/traffic_fleet.cpp)
- **Llamada a física**: `world_->step(dt)` en línea 113.
- **Ubicación**: después del bucle que actualiza los coches individualmente.
- **Orden de ejecución**: 
  1. Iterar sobre todos los vehículos y actualizar su comportamiento (IA, control, colisiones con otros vehículos).
  2. Una sola llamada a `world_->step(dt)` para aplicar físicas una vez al tick.

#### `Block01::update()` (game/src/block01.cpp)
- **Llamada a física**: `world_.step(dt)` en línea 129.
- **Ubicación**: después de las actualizaciones de vehículos, peatones y cámaras.
- **Orden de ejecución**:
  1. Actualizar estado de vehículo principal.
  2. Actualizar peatones y NPC en el bloque.
  3. Actualizar controladores de cámara y HUD (lectura, no escritura).
  4. Una sola llamada a `world_.step(dt)` para aplicar físicas una vez al tick.

### Diagrama temporal del ciclo actual

```
┌─────────────────────────────────────────────────────────────┐
│                    TICK DEL BUCL                             │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  [Entrada]                                                   │
│  ↓                                                            │
│  [TrafficFleet::update()]                                     │
│    · Actualizar IA de cada vehículo                          │
│    · Resolver colisiones entre vehículos                      │
│    ↓                                                          │
│    · world_->step(dt) ← ÚNICA LLAMADA A FÍSICA               │
│  ↓                                                            │
│  [Block01::update()]                                          │
│    · Actualizar vehículo principal                            │
│    · Actualizar peatones                                      │
│    ↓                                                          │
│    · world_.step(dt) ← ÚNICA LLAMADA A FÍSICA                 │
│  ↓                                                            │
│  [Eventos + Commit]                                          │
│  ↓                                                            │
│  [Render con interpolación]                                   │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

**Nota importante**: Aunque aparecen dos llamadas en el código (una en `TrafficFleet` y otra en `Block01`), estas son las únicas que existen. Ambas se consideran parte de la misma "fase de simulación" del bucle principal, con la distinción de que:
- `TrafficFleet` gestiona los vehículos autónomos.
- `Block01` gestiona el bloque actual con entidad principal y peatones.

En una arquitectura más centralizada, estas dos llamadas podrían consolidarse en un único subsistema de nivel (`Level` o `WorldManager`), pero por ahora se mantienen separadas para modularidad. Si en el futuro se desea consolidar, debe asegurarse que haya exactamente una llamada global a física por tick.

### Verificación automática

Para garantizar el cumplimiento de este requisito, se pueden añadir:
- **Assertions en el release build** (no críticos): contar las llamadas acumuladas a `step()` y alertar si supera 1 por tick.
- **Tracy markers**: marcar el inicio y fin de la fase de simulación para debugging visual.
- **Instrumentación**: contar llamadas y exponer una métrica de telemetría para monitoreo en runtime.

### Referencias
- `game/src/traffic_fleet.cpp`: línea 113
- `game/src/block01.cpp`: línea 129
