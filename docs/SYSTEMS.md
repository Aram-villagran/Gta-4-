# SYSTEMS — Descomposición funcional

> Módulo 01 del brief. Estado: **diseñado en documento**, sin implementación. La columna «Estado» distingue lo especificado, lo parcialmente especificado y lo que sigue abierto.

## 1. Criterio

Cada subsistema se describe por: problema que resuelve, entradas, salidas, dependencias, consumidores, coste computacional y estrategia de reproducción. Un subsistema que no puede describirse así todavía no está entendido.

## 2. Catálogo

| # | Subsistema | Problema | Entradas | Salidas | Depende de | Consumido por | Coste | Estado |
|---|---|---|---|---|---|---|---|---|
| 1 | Núcleo de ejecución | Ordenar el tiempo y el trabajo | Reloj, entrada | Paso de simulación, snapshot | Plataforma | Todo | Bajo/medio | Especificado |
| 2 | Mundo y entidades | Representar objetos del mundo y su localización | Recursos, streaming | Registro de entidades, partición espacial | Núcleo, recursos | Simulación, render | Medio | Especificado |
| 3 | Recursos y streaming | Cargar/descargar contenido sin hitches | Posición y velocidad del jugador | Handles listos, entidades creadas | Núcleo, IO | Mundo, render, audio | Alto (I/O) | Especificado parcial |
| 4 | Física | Simular cuerpos, contactos y restricciones | Transformadas, impulsos | Nuevas transformadas, contactos, eventos | Mundo | Vehículos, personajes, objetos, cámara | Alto | Especificado |
| 5 | Vehículos | Conducir de forma creíble y configurable | Comandos, estado físico | Movimiento, daño, eventos | Física, mundo | Tráfico, jugador, audio, cámara | Alto | Especificado |
| 6 | Personajes y ragdoll activo | Cuerpo que reacciona y se recupera | Fuerzas, objetivos posturales | Pose, equilibrio, contactos | Física, animación | IA, reglas, audio | Muy alto | Especificado |
| 7 | Animación | Dar continuidad visual al movimiento | Estado físico, decisiones, clips | Pose de esqueleto, eventos de animación | Recursos, personajes | Render, audio | Medio/alto | Parcial |
| 8 | IA de peatones | Comportamiento autónomo creíble | Percepción, memoria, personalidad | Decisiones, órdenes de locomoción | Navegación, percepción | Tráfico, reglas | Alto | Especificado |
| 9 | Percepción | Que los NPC sepan solo lo que pueden percibir | Mundo, eventos | Estímulos con confianza | Mundo, física | IA, policía, testigos | Medio | Especificado |
| 10 | Navegación | Rutas coherentes por calle y acera | Grafo de vías, origen/destino | Ruta, waypoints | Mundo | Peatones, tráfico, policía | Medio | Especificado |
| 11 | Tráfico | Sistema colectivo de vehículos | Grafo, semáforos, obstáculos | Movimiento de flota, eventos | Navegación, vehículos | Reglas, audio, cámara | Alto | Especificado |
| 12 | Combate | Resolver daño y reacciones | Entrada, estado de personajes | Impactos, daño, eventos | Física, animación, IA | Reglas, HUD | Medio | Parcial |
| 13 | Delitos y testigos | Convertir acciones en consecuencias | Eventos del mundo | Delito con testigos y ubicación | Percepción, eventos | Policía, HUD | Bajo/medio | Especificado |
| 14 | Policía y wanted level | Respuesta escalada y creíble | Delitos, percepción policial | Órdenes a unidades, estado de búsqueda | Navegación, IA, tráfico | HUD, audio | Medio/alto | Especificado |
| 15 | Misiones | Lógica de alto nivel desacoplada | Eventos, scripting | Objetivos, diálogos, cambios de mundo | Eventos, scripting | Mundo, HUD, audio | Medio | Especificado |
| 16 | Interacción | Jugador ↔ objetos/vehículos/puertas | Proximidad, entrada | Acciones y transiciones | Mundo, animación | Reglas, cámara | Medio | Especificado |
| 17 | Audio 3D | Sonido coherente con el mundo | Eventos, posición de cámara | Mezcla final | Recursos, mundo | Presentación | Medio | Especificado parcial |
| 18 | Render | Representar la ciudad | Snapshot del mundo, cámara | Imagen | Recursos, mundo | Presentación | Alto (GPU) | Especificado parcial |
| 19 | Interfaz | Mostrar estado y recibir órdenes | Estado de juego | HUD, menús | Reglas | Presentación | Bajo | Especificado |
| 20 | Persistencia | Guardar y restaurar progreso | Estado serializable | Ficheros versionados | Mundo, reglas | Carga de partida | Bajo | Parcial |

## 3. Detalle de los subsistemas críticos

### 5. Vehículos

- Modelo: cuerpo rígido único + 4 raycasts de rueda, suspensión muelle-amortiguador, Pacejka simplificada con círculo de fricción, tren motriz con curva de par, caja automática de 6 marchas con corte de par en el cambio y dirección delantera con Ackermann.
- Por qué raycast y no ruedas con constraint completo: coste estable con muchos vehículos y control directo de la fuerza normal; el constraint completo se reserva para casos especiales.
- Integración: fuerzas de rueda aplicadas en el anclaje de la suspensión; giro de rueda resuelto con un sistema lineal acoplado 2×2 (chasis-rueda) estable a 1/60 s; relajación lateral del neumático de 0,06 s.
- Rueda bloqueada: coeficiente de deslizamiento 0,85·μ mientras el freno supera el par que el neumático transmite; sin ABS ni reparto dinámico.
- Estados de daño por zona (frontal, lateral, trasero, motor) que modificarán par máximo, alineación y fricción — **pendiente (P2.4)**.
- Ver ADR-0012, ADR-0002 y KNOWN_LIMITATIONS §2. Estado: implementado el núcleo mecánico (P2.1–P2.3); daño y transiciones pendientes.

### 6. Personajes y ragdoll activo

- Fases: (a) ragdoll pasivo en Jolt; (b) controlador PD con objetivos de pose y límites articulares; (c) equilibrio sobre centro de masas y polígono de apoyo; (d) recuperación y protección de cabeza; (e) interacción con vehículos.
- No es Euphoria: es control procedimental propio. Las diferencias se documentan en KNOWN_LIMITATIONS.
- Criterio de avance por fase, no por sensación subjetiva: ver TESTING §4.

### 8–11. IA, percepción, navegación y tráfico

- Percepción: cono visual (≈110°, 40 m), línea de visión por raycast, audición por radio de evento con atenuación, memoria de 10–20 s por estímulo.
- Decisión de peatones: utilidad sobre objetivos + HTN para rutinas (caminar, esperar, cruzar, huir, llamar). FSM solo para locomoción.
- Tráfico: grafo de carriles + modelo de seguimiento IDM + FSM de intersección (aproximación, espera, cruce, salida).
- La policía comparte vehículo y navegación con el tráfico, con capa de comportamiento propia.

### 3. Streaming

- Celdas de 128 m; anillos activo/preload/inactivo; hysteresis 10 %; cancelación de cargas obsoletas.
- Presupuesto por frame; las cargas completadas se aplican al inicio del siguiente paso.
- Métricas: ms por frame, bytes cargados, pico de memoria, hitches.

### 17–18. Audio y render

- Audio: grafo de buses, voces con prioridad, espacialización, oclusión por raycast, Doppler.
- Render: pipeline moderno desacoplado de la estética original. La fidelidad buscada es funcional (materiales, clima, iluminación coherentes con la simulación).

## 4. Interacciones que el proyecto debe demostrar

Ciclo completo mínimo (Block 01 y siguientes):

1. Vehículo circula, frena y gira según su modelo.
2. Peatón percibe el vehículo, decide y evita.
3. Colisión genera evento; el evento alimenta audio y reglas.
4. Cámara sigue sin atravesar geometría.
5. Entrada/salida de vehículo mantiene coherencia de posiciones.

Cada una tiene escenario y umbral en [TESTING.md](TESTING.md).
