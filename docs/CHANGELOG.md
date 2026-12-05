# CHANGELOG

Formato basado en Keep a Changelog; versionado semántico del proyecto.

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
