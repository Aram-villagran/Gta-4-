# CHANGELOG

Formato basado en Keep a Changelog; versionado semántico del proyecto.

## [Sin publicar]

### Corregido

- `JobSystem::parallel_for`: carrera entre lotes consecutivos. Un worker que despertaba tarde podía seguir en `run_chunks()` leyendo `chunk_count_`, `total_` y `body_` mientras el llamante publicaba el lote siguiente; podía repetir un bloque, descuadrar `remaining_` y regresar con trabajo aún corriendo. Ahora `parallel_for` no publica un lote hasta que `active_workers_` vuelve a 0. [CONFIRMADO con ThreadSanitizer]
- `parallel_for` ya no copia la `std::function` en cada llamada (guarda un puntero al callable del llamante): una asignación menos por lote.

### Validado

- Tests `[jobs]` nuevos: 20 000 lotes pequeños seguidos sin bloques repetidos y pool usable tras una excepción. Con ThreadSanitizer (clang, macOS): el código anterior reporta 5 carreras, el nuevo ninguna.
- Costo: +3,7 µs por `parallel_for` en un lote de 64k floats (14,7 → 18,4 µs), por esperar a los workers atrasados.

## [0.9.0] — 2026-12-05 (P3.3, IDM y flota de tráfico)

### Añadido

- `liberty::game::IdmModel`: modelo de seguimiento Intelligent Driver Model [PROPUESTO] con término de carretera libre y término de interacción; devuelve la aceleración en función de la velocidad, la separación libre y la velocidad del líder.
- `liberty::game::TrafficFleet`: flota de vehículos IA sobre `RoadNetwork`. Combina `LaneFollower` con `IdmModel`, elige como líder el coche más cercano por delante a lo largo de la ruta (mismo carril o continuaciones, hasta 8 saltos) y actualiza en tres fases fijas —mandos con el estado previo, vehículos y una sola `world.step`— para que el orden de iteración no altere el resultado.
- `make_ring(100)`: anillo de prueba de cuatro carriles de 100 m unidos en ciclo, sobre el que circula la flota en el escenario con giros.
- Banco `--traffic-metrics`: dos escenarios de 10 minutos simulados sin ventana (recta de 20 km y anillo con 20 coches); devuelve 2 si alguna comprobación sale de su ventana.
- Tests `[traffic]` con prefijo `trafico:`: modelo de seguimiento, estabilidad de la separación en un platoón y veinte coches en el anillo sin colisiones.

### Validado

- 73/73 tests en verde en Debug y en Release (3 casos y 15 aserciones nuevos).
- Banco `--traffic-metrics`, idéntico en Debug y Release: recta con separación mínima entre centros **19,78 m**, separación libre en régimen **48,58 m**, oscilación **4,2 %** y **13,41 m/s** de media; anillo con separación mínima **14,35 m**, **7,60 m/s** de media y **924** cambios de carril.
- Un seguidor detrás de un líder sin límite converge a la separación de equilibrio del IDM y la mantiene con variación por debajo del 20 % durante el último minuto.

### Estado de fase

- P3 en curso: P3.1, P3.2 y P3.3 completadas. Siguiente: P3.4 (intersecciones y semáforos).

## [0.8.0] — 2026-12-05 (P3.2, seguimiento de carril)

### Añadido

- `liberty::game::LaneFollower`: seguidor de carril [PROPUESTO] sobre el vehículo real. Proyecta la pose sobre el carril (progreso y error lateral), elige la mira por delante según la velocidad (4 m + 0,8 s·v, máx. 14 m), gira por persecución pura con error de rumbo, suaviza la dirección a 8 s⁻¹ y ajusta acelerador o freno contra el límite del carril.
- Transición automática al siguiente carril al superar el final; `set_speed_limit_override` impone un límite externo menor (previsto para el IDM de P3.3).
- Banco `--lane-metrics`: manzana en cruz, corrección de 1,2 m de desplazamiento lateral y límite de 8 m/s; devuelve 2 si alguna comprobación sale de su ventana.
- Tests `[lane]` con prefijo `carril:`: seguimiento y transición, corrección lateral, límite del carril y prioridad del límite externo.

### Validado

- 70/70 tests en verde en Debug y en Release (4 casos y 10 aserciones nuevos).
- Banco `--lane-metrics`, idéntico en Debug y Release: desviación lateral máxima **0,00 m** y cruce en **4,35 s**; corrección de **1,20 m a 0,08 m**; límite de 8 m/s con máximo y final **7,98 m/s**.
- El límite externo prevalece: con carril a 13,9 m/s y override de 5 m/s, la velocidad se estabiliza en 5 ± 1 m/s.

### Estado de fase

- P3 en curso: P3.1 y P3.2 completadas. Siguiente: P3.3 (IDM y flota de 20 vehículos).

## [0.7.0] — 2026-12-05 (P3.1, red viaria)

### Añadido

- `liberty::game::RoadNetwork`: grafo viario 2D [PROPUESTO] con nodos en el plano XZ y carriles rectos de nodo a nodo; cada carril guarda longitud, límite de velocidad, desplazamiento lateral y los carriles alcanzables.
- Consultas de geometría sin asignaciones: `point_at`, `point_at_offset` y `heading_at`, con `s` acotado a la longitud del carril.
- `connect` solo admite carriles contiguos (el final de uno es el origen del otro); cualquier otra combinación devuelve falso sin tocar la red.
- `RoadNetwork::make_cross`: manzana de prueba en cruz con 5 nodos, 8 carriles (ida y vuelta por brazo, por la derecha, separados 3,5 m) y cuatro conexiones rectas.
- Tests `[road]` con prefijo `red:`: geometría y acotado, desplazamiento a la derecha, reglas de conexión y manzana en cruz.

### Validado

- 66/66 tests en verde en Debug y en Release (4 casos y 42 aserciones nuevos).
- La manzana en cruz mide 40 m por brazo, tiene 4 continuaciones rectas y 4 salidas sin continuación, y sus 8 rumbos coinciden con la dirección geométrica.
- Las consultas de geometría no asignan memoria y dos redes iguales son idénticas bit a bit.

### Estado de fase

- P3 (navegación y tráfico) en curso: P3.1 completada. Siguiente: P3.2 (seguimiento de carril).

## [0.6.0] — 2026-12-05 (P2.5, Block 01 y milestone M1)

### Añadido

- `liberty::game::PedestrianController`: peatón mínimo [PROPUESTO] que recorre una polilínea en ping-pong a 1,4 m/s y cede el paso al coche cuando el tiempo hasta el choque baja de 3 s con línea de visión libre; reanuda con 5 s de holgura. Cápsula vertical de 0,35 m de radio sin esqueleto ni animación.
- `liberty::game::Block01`: escena completa de la manzana — calzada de 8 m a lo largo de +Z, aceras de 3,2 m, fachadas, suelo de seguridad, coche aparcado, jugador junto a la puerta, peatón que cruza y peatón de acera—, con cámara de persecución al conducir y de seguimiento a pie, y `update` como único punto de paso de la física.
- Vista `--block01` en el sandbox: depuración cenital en SDL3 con coche, jugador, peatones (el que cede se pinta en rojo) y la cámara activa; WASD o flechas, E para entrar o salir y ESC para cerrar.
- Banco `--block01-metrics`: 0–50 km/h en la manzana, paso junto al peatón y error de reaparición al salir; devuelve 2 si alguna métrica sale de la ventana.
- Tests `[pedestrian]` (100 semillas de evitación y cede/reanuda) y `[block01]` (flujo entrar → conducir → frenar → salir y determinismo de dos ejecuciones idénticas).

### Cambiado

- `Block01::world()` gana sobrecarga `const` para que las vistas de depuración consulten transformadas sin acceso mutable.

### Validado

- 62/62 tests en verde en Debug y en Release.
- Peatón que cruza: **100/100 semillas** sin solapamiento con el OBB del coche (15–70 km/h); distancia mínima centro a centro 2,09 m.
- Block 01: **0–50 km/h = 3,92 s**, el peatón cede el paso, distancia mínima al peatón **5,92 m** y error de salida **0,004 m**.
- Métricas P2.1–P2.4 sin cambios: `0–100 = 8,32 s`, `frenada = 11,872 m`, `radio = 3,80 m (+0,1 %)`, choque de referencia con frontal 0,35.
- Dos ejecuciones con el mismo guion producen estado idéntico, incluida la cámara.
- Captura Tracy Release de Block 01 (7.676 frames, 606 pasos): `vehicle update` 19,2 µs de media y 67,4 µs de máximo por paso; frame p99 3,58 ms.
- `Block01::update` sin asignaciones: 0 allocs y 0 frees en 351 pasos de conducción, frenada y salida.

### Estado de fase

- Gate de P2 **aprobado** el 2026-12-05; P3 (navegación y tráfico) iniciada.

## [0.5.0] — 2026-12-05 (P2.4, daño, transiciones y cámara de conducción)

### Añadido

- `liberty::game::VehicleDamage`: daño por zonas (frontal, trasera, izquierda, derecha y motor) acumulado por impactos, con efectos monótonos sobre par máximo, ángulo de dirección, desvío de dirección y adherencia por rueda [PROPUESTO].
- `PhysicsWorld::set_contact_callback`: aviso de contactos nuevos de Jolt con puntos en ambos cuerpos, normal, velocidad de cierre y transformadas de los dos cuerpos (necesarias porque el mundo está bloqueado durante el aviso).
- `PhysicsWorld::set_body_active`: saca y devuelve un cuerpo a la simulación sin destruirlo; lo usa la entrada/salida del jugador.
- `liberty::game::VehicleInteraction`: entrada y salida del jugador con radio de 2 m, puerta en el costado izquierdo apoyada por raycast y error de recolocación < 2 cm.
- `liberty::game::ChaseCamera`: cámara de conducción detrás del vehículo con guiñada retardada (4 s⁻¹) y colisión por `FollowCamera`.
- `VehicleController::handle_contact` / `apply_impact` / `damage()`: el impacto se traduce al marco local del chasis y se asigna a una zona; el daño escala el par del tren motriz, el límite de dirección y la fricción de cada neumático (`TireInput::friction_scale`).
- Banco `--vehicle-damage`: choque contra pared con el aviso de contactos real, informe de zonas y de los factores resultantes.
- Tests `[damage]`, `[interaction]`, `[camera]` (persecución) y dos de física: aviso de contactos y cuerpo inactivo.

### Corregido

- El observador de contactos no puede consultar `PhysicsWorld` (Jolt bloquea el mundo y lanza un assert de prioridad de cerrojo): el evento lleva ahora las transformadas de ambos cuerpos y `handle_contact` las usa.

### Validado

- 58/58 tests en verde en Debug y en Release.
- Choque a 58,1 km/h contra pared: zona frontal 0,35, factor de dirección 0,79, resto de zonas intactas.
- Métricas P2.1–P2.3 sin cambios con daño nulo: `0–100 = 8,32 s`, `frenada = 11,872 m`, `radio = 3,80 m (+0,1 %)`.
- Entrada/salida: error horizontal al salir < 2 cm y cápsula apoyada sobre el suelo.

### Pendiente en P2

- P2.5 (integración de Block 01) y medición Tracy específica del vehículo.

## [0.4.0] — 2026-12-05 (P2.1–P2.3, núcleo mecánico del vehículo)

### Añadido

- `liberty::game::VehicleConfig`: parámetros de referencia de un sedán [PROPUESTO] — masa, batalla, vía, suspensión, inercia de rueda, curva de par, marchas, frenos, dirección y neumático.
- `liberty::game::Drivetrain`: curva de par con pico a 4200 rpm, caja automática de 6 marchas, corte de par de 0,25 s en el cambio y limitador de régimen.
- `liberty::game::TireModel`: Pacejka simplificada con rigideces derivadas de los picos objetivo y círculo de fricción.
- `liberty::game::VehicleController`: chasis rígido con 4 raycasts, suspensión muelle-amortiguador, sistema lineal acoplado 2×2 rueda-chasis, reparto de freno delantero/trasero, control de tracción y dirección de Ackermann.
- `PhysicsWorld`: `mass`, `accumulated_force`, `accumulated_torque` y `add_force_at` para diagnóstico y para aplicar fuerzas de rueda fuera del centro de masas.
- Banco `--vehicle` en el sandbox: asentamiento, 0–100 km/h, frenada desde 50 km/h y radio de giro estacionario; devuelve 2 si alguna métrica sale de la ventana.
- Tests `[vehicle]` de asentamiento, aceleración, frenada y radio de giro, y dos tests de regresión de `AddForce` (lineal y par).

### Corregido

- Jolt aplicaba 0,05 de amortiguamiento lineal y angular por defecto en cada cuerpo dinámico: equivalía a ~1750 N de resistencia a 25 m/s y falseaba la aceleración. Se fija a 0 y las pérdidas se modelan explícitamente.
- El punto de aplicación de las fuerzas de rueda pasa de la huella del neumático al anclaje de la suspensión: elimina la excitación de guiñada de dos ciclos que reducía el agarre medio.
- Relajación lateral del neumático (0,06 s) para que la rigidez lateral explícita no excites el modo de 2 ciclos a 60 Hz.
- Dirección de Ackermann: con un ángulo común en las dos ruedas delanteras, en radios pequeños una deriva y la otra arrastra; el radio medido superaba el modelo en 8–13 %. Con Ackermann el error baja a +0,1 %.
- Rueda bloqueada con coeficiente de deslizamiento 0,85 en lugar de evaluar la fórmula mágica en deslizamiento −1 (que daba casi cero).
- Los tests usan nombres ASCII: CTest no resuelve correctamente un filtro con acentos en la consola de Windows.

### Validado

- 46/46 tests en verde en Debug y en Release.
- Asentamiento: `y=0,973 m`, 4 contactos, ralentí estable.
- 0–100 km/h: **8,32 s** (objetivo 8,5 ± 0,5), 3.ª marcha a 4872 rpm.
- Frenada 50 km/h → 0: **11,872 m** en 1,617 s (objetivo 12 ± 1), con `max_brake_torque = 4700 Nm`.
- Radio de giro estacionario: **3,80 m** frente a 3,80 m del modelo cinemático (**+0,1 %**, objetivo ±5 %), medido sobre el eje trasero a 0,58 m/s con volante a tope.
- Cifras idénticas en Debug y Release (determinismo intra-binario).

### Pendiente en P2

- P2.4 (daño por zonas, entrada/salida, cámara de conducción) y P2.5 (integración de Block 01).
- Medición Tracy específica del vehículo y captura EV-E-001/002/003 contra el original legítimo.

## [0.3.0] — 2026-12-05 (P1 cerrada)

### Gate

- Gate de P1 aprobado por el usuario el 2026-12-05. P1 queda cerrada; se inicia P2 (vehículos).

### Añadido

- Dependencias: Jolt Physics 5.7, glm y EnTT mediante manifiesto vcpkg.
- `liberty::physics::PhysicsWorld`: mundo de paso fijo sobre Jolt con cajas estáticas y dinámicas, esferas y cápsulas; raycasts con normal y exclusión de un cuerpo; CCD conmutable. La API usa `glm` y no expone tipos de Jolt.
- `liberty::physics::PhysicsWorld::add_upright_capsule`: cápsula dinámica con rotación bloqueada para el jugador.
- Módulo `liberty::game`:
  - `PlayerController`: cápsula de 0,35 m de radio y 1,8 m de altura total, 80 kg, velocidad 5,5 m/s, salto de 5 m/s y detección de suelo por raycast.
  - `FollowCamera`: cámara orbital de 5 m con colisión por raycast, margen de 0,3 m, acercamiento inmediato ante obstáculo y recuperación suavizada.
- `--physics` en el sandbox: 100 repeticiones de CCD contra pared fina y estrés de 200 cuerpos con p50/p99.
- `--scene` en el sandbox: escena cenital SDL3 con suelo, pared, 10 cajas y una esfera, paso fijo 1/60 y estadísticas de FPS.
- `--camera-stress`: recorrido headless de 30 minutos (108.000 pasos) con 12 pilares, mide penetración máxima y devuelve código 3 si supera 5 cm.
- Tests de física, jugador y cámara; la suite pasa de 21 a 32 casos.

### Validado

- 32/32 tests en verde en Debug y en Release.
- CCD a 150 km/h contra pared de 5 cm: 100/100 sin atravesarla.
- Estrés de 200 cuerpos, 600 pasos: p99 de 0,344–0,618 ms en Release (presupuesto ≤ 4 ms); 6,401 ms en Debug, no representativo.
- Recorrido de cámara de 30 minutos: 108.000 pasos, penetración máxima 0,0000 m, 0 violaciones de 5 cm, distancia en [0,947, 5,000] m.
- Hash de cámara `d80f2c6a36fa7c7a` idéntico en Debug y Release, y entre repeticiones.
- Escena visual: 13 cuerpos, 60 pasos fijos por segundo, entre 529 y 749 fps sin VSync en Debug/Release.
- Captura Tracy Release de la escena: 5.160 frames, `scene step` con media 1,97 µs y p99 de frame 4,626 ms.
- Jolt ya no rompe el proceso en Debug: las aserciones se registran en stderr y el fallo se ve como test rojo.

### Pendiente en P1

- Nada: los criterios de salida quedaron medidos y el gate fue aprobado.

## [0.2.0] — 2026-12-05

### Añadido

- Fase P0 (núcleo de servicios), sin clases de juego:
  - `FixedStepClock`: paso fijo 1/60, acumulador, clamp de tiempo de pared, máximo de pasos por avance y alpha de interpolación.
  - `JobSystem`: `parallel_for` por chunks con participación del llamante, barrera implícita y propagación de excepciones.
  - `LinearArena`: asignación alineada O(1) con reset y high-water mark.
  - `ObjectPool<T, Capacity>`: capacidad fija con free list.
  - `EventBus` tipado con cola diferida FIFO y almacenamiento inline/heap.
  - `Log` con niveles y macros de profiling (`LIBERTY_ZONE_SCOPED`, `LIBERTY_FRAME_MARK`).
  - `AllocationProbe`: contador global de asignaciones mediante reemplazo de `operator new/delete`, con variantes alineadas y `nothrow`.
  - Zonas Tracy en `JobSystem::parallel_for`, `EventBus::dispatch` y en la actualización de frame del sandbox.
- Sandbox SDL3 con ventana 1280×720, modo `--headless N` (N×60 pasos fijos) y `--window-seconds N` para capturas.
- Suite Catch2: 21 tests (reloj, jobs, memoria, eventos, determinismo, contador de asignaciones).
- Build reproducible con CMake + vcpkg manifest (`sdl3`, `catch2`, `tracy`) y registro en CTest.

### Validado

- Compilación limpia con MSVC 14.44 (Build Tools 2022) y Windows SDK 10.0.26100.
- 21/21 tests en verde.
- Sandbox headless determinista entre ejecuciones: 600 pasos, hash `366a03c93a4e02f2` en ambas.
- Cero asignaciones en el paso de simulación: `sim_allocs=0 sim_frees=0` en 600 pasos.
- Captura real de Tracy 0.15.0 sobre el sandbox: 5.079 frames, 10.514 zonas, con `JobSystem::parallel_for` (360), `EventBus::dispatch` (5.077) y `frame update` (5.077) presentes en el CSV exportado.

### Notas

- La captura se hizo sobre build Debug y sin VSync; sus tiempos no representan release.
- El contador cubre el `operator new/delete` del ejecutable; no mide asignaciones directas con `malloc` de bibliotecas de terceros.

## [0.1.0] — 2026-12-05

### Añadido

- Estructura inicial del proyecto y documentación fundacional (Fase A).
- Diagnóstico de viabilidad y selección tecnológica aprobados.
- `README.md`, `RESEARCH.md`, `EVIDENCE.md`, `ARCHITECTURE.md`, `SYSTEMS.md`, `ROADMAP.md`, `DECISIONS.md`, `TESTING.md`, `PERFORMANCE.md`, `KNOWN_LIMITATIONS.md`.
- ADR-0001 a ADR-0007: stack, física, ECS, scripting, alcance, determinismo y recursos.

### Notas

- Sin código todavía. Fase P0 pendiente de aprobación.
