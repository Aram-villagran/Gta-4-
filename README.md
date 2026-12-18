# LIBERTY

Proyecto de reconstrucción técnica de la **arquitectura funcional** de un mundo abierto urbano, tomando Grand Theft Auto IV (Rockstar North, 2008) como objeto de estudio. No se reproduce el juego: se reconstruyen sus subsistemas, se documentan sus interacciones y se implementa una alternativa propia, medible y validada experimentalmente. Sobre todo con el objetivo de ser un juego con una experiencia y gráficos realistas que sea capaz de ser ejecutado en hardware modesto.

## Estado

- **Núcleo C++:** P0, P1 y P2 cerradas con gate aprobado (2026-12-05). P3 en curso: P3.1–P3.3 completadas, P3.4 (intersecciones y semáforos) con código y tests, pendiente de gate. **99/99 tests** en CTest (Release). [CONFIRMADO]
- **Slice jugable (`liberty_godot/`):** distrito procedimental con tráfico, peatones con IA, policía, combate, clima, récords y ajustes gráficos (sin guardado de partida completa, ver «Guardado» abajo). **1218/1218** comprobaciones en `slice2_smoke.gd` y **22/22** en `vehicle_bench.gd`. [CONFIRMADO]
- **Slice 12 (endurecimiento, escala y fiabilidad):** `GripModifierStack`, `LaneLeaderIndex` con Comb Sort $O(N \log N)$, `ProjectileOwnerGuard`, `VehicleChainExplosion`, `MolotovTickGuard`, `WitnessCallState`, `NodeHealthGuard`, `IntersectionApproachRegistry`, `TrafficLodTierSolver`, `TrafficFleet`, `AsyncConditionWaiter`, `DeterministicTestClock`, `RagdollSettleGuard`, `VehicleInputFuzzer`, `VehicleInvariantProbe` y `SoakLeakProbe`. Métricas verificadas en [docs/SLICE12_BENCHMARKS.md](docs/SLICE12_BENCHMARKS.md). [CONFIRMADO]
- **Slice 13B / Paridad C++20 P3.4–P3.5:** `TrafficLodActuator` y `EmergencyPreemptionCoordinator` activos en `traffic_fleet.gd`, con paridad en el núcleo C++ (`liberty::traffic::TrafficLodSolver` e `IntersectionPreemptionFsm` en `liberty_core`). **Gate M2 cerrado**: 0 cruces en rojo en 10 min / 36.000 ticks con 40 vehículos en C++20. Detalle en [docs/SLICE12_BENCHMARKS.md](docs/SLICE12_BENCHMARKS.md) y [docs/PERFORMANCE.md](docs/PERFORMANCE.md) §8.1. [CONFIRMADO]
- La relación entre ambos la fija [ADR-0014](docs/DECISIONS.md#adr-0014--relación-entre-el-núcleo-c-y-liberty_godot). Detalle por fase en [docs/ROADMAP.md](docs/ROADMAP.md).

## Guardado (estado actual)

Lo que hoy persiste entre sesiones es acotado: los **récords** en `user://liberty_records.json` y los **ajustes gráficos** en `user://graphics.cfg`. **No se guarda la partida completa**: posición, salud, dinero, estrellas, misiones y estado del mundo no se serializan, así que al reiniciar se vuelve al estado inicial con solo los récords y los ajustes anteriores. Como base para un guardado completo existe un esqueleto `SaveService` (`liberty_godot/scripts/core/save_service.gd`) con formato versionado `{"version": 1, "sections": {}}`, escritura atómica y registro de secciones (`save_id`, `capture`, `restore`); todavía ningún sistema registra una sección en él, así que aún no persiste estado de partida.

## Estructura

```
LIBERTY/
├── engine/          # Núcleo C++: bucle fijo, jobs, memoria, eventos, física (Jolt)
├── game/            # Sistemas de juego C++: vehículo, red viaria, tráfico, peatón
├── apps/sandbox/    # Ejecutable liberty_sandbox con los bancos de métricas
├── tests/           # Tests Catch2 registrados en CTest
├── liberty_godot/   # Vertical slice jugable en Godot 4.7.1 (GDScript)
└── docs/            # Arquitectura, ADR, roadmap, rendimiento y evidencias
```

## Sistema → Dueño

| Sistema | Dueño | Nota |
|---|---|---|
| Bucle fijo, jobs, memoria, eventos | C++ | Hash determinista, `sim_allocs=0` |
| Física base (cuerpos, CCD, queries) | C++ | Jolt 5.7 |
| Dinámica de referencia del vehículo | C++ | Tren motriz, Pacejka, daño por zonas |
| Red viaria, IDM, intersecciones | C++ | Referencia medida de tráfico |
| Render, cámara jugable y HUD | Godot | Forward+ |
| Streaming urbano y distrito | Godot | Distrito procedimental |
| Vehículo jugable | Godot | `vehicle_bench.gd` 22/22 |
| Tráfico civil e IA de peatones | Godot | `AiScheduler` por niveles |
| Policía, combate, clima, récords y ajustes gráficos | Godot | Cubiertos por `slice2_smoke.gd` |

Regla de convergencia (ADR-0014): nada se porta a GDExtension sin un benchmark que demuestre el cuello de botella en GDScript.

## Requisitos

- CMake ≥ 3.25 y C++20: MSVC (Visual Studio 2022 Build Tools, workload C++) es la cadena probada; Clang y GCC compilan el mismo código, sin preset dedicado todavía.
- vcpkg con `VCPKG_ROOT` definido. Dependencias en `vcpkg.json`: SDL3, Catch2, Tracy, Jolt Physics, glm y EnTT.
- Godot 4.7.1 o posterior (binario console en Windows para el modo headless).

## Compilar y probar

Núcleo C++ (99/99):

```powershell
cmake --preset windows
cmake --build --preset release
ctest --preset release
```

Para Debug: `cmake --build --preset debug` y `ctest --preset debug`.

Slice de Godot, desde la raíz del repositorio:

| Suite | Comando | Resultado actual |
|---|---|---|
| Prueba funcional | `godot --headless --path liberty_godot -s res://tools/slice2_smoke.gd` | 1218/1218 |
| Banco del vehículo | `godot --headless --path liberty_godot -s res://tools/vehicle_bench.gd` | 22/22 |
| Variedad de NPC | `godot --headless --path liberty_godot -s res://tools/slice11_variety_checks.gd` | 978/978 |

## Modos del sandbox

| Comando | Qué hace |
|---|---|
| `liberty_sandbox.exe` | Ventana con bucle fijo, jobs y eventos |
| `liberty_sandbox.exe --headless 10` | 600 pasos deterministas y comprobación de cero asignaciones |
| `liberty_sandbox.exe --physics` | CCD 100/100 y estrés de 200 cuerpos con p50/p99 |
| `liberty_sandbox.exe --scene --window-seconds 10` | Escena cenital con suelo, pared, cajas y esfera |
| `liberty_sandbox.exe --camera-stress` | Recorrido de cámara de 30 min; falla si penetra más de 5 cm |
| `liberty_sandbox.exe --vehicle` | Asentamiento, 0–100 km/h, frenada desde 50 km/h y radio de giro |
| `liberty_sandbox.exe --vehicle-damage` | Choque contra pared con el aviso de contactos real |
| `liberty_sandbox.exe --block01` | Block 01 jugable en cenital: WASD/flechas, E para entrar o salir |
| `liberty_sandbox.exe --block01-metrics` | 0–50 km/h, evitación del peatón y error de salida |
| `liberty_sandbox.exe --lane-metrics` | Seguimiento de carril, corrección lateral y límite de velocidad |
| `liberty_sandbox.exe --traffic-metrics` | 20 coches en recta y en anillo durante 10 min: separación, oscilación y colisiones |

## Principios

1. **No inventar.** Cada afirmación lleva etiqueta: `[CONFIRMADO]`, `[OBSERVADO]`, `[INFERIDO]`, `[PROPUESTO]`, `[DESCONOCIDO]`.
2. **Ningún dato propietario.** Sin código, arte, audio ni texto de GTA IV. Solo comportamiento observable y documentación pública.
3. **Métricas antes que impresiones.** Cada sistema tiene criterios de aceptación numéricos.
4. **Progreso = sistemas integrados y validados**, no líneas de código ni demos visuales.

## Decisiones aprobadas (sesión 0)

- Alcance: arquitectura funcional + vertical slice medible, no recreación del juego.
- Stack: C++20 + Jolt Physics + EnTT, motor propio (ADR-0001), con Godot como slice jugable (ADR-0014).
- Ritmo: fases con entregables cada 4–6 semanas y gate de aprobación en cada cambio arquitectónico.

## Documentación

| Documento | Contenido |
|---|---|
| [docs/RESEARCH.md](docs/RESEARCH.md) | Contexto histórico y tecnológico de GTA IV, fuentes, incógnitas |
| [docs/EVIDENCE.md](docs/EVIDENCE.md) | Protocolo y registro de evidencias experimentales |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Capas, ciclo de ejecución, hilos, memoria, ECS, eventos |
| [docs/SYSTEMS.md](docs/SYSTEMS.md) | Descomposición funcional: 20 subsistemas |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Fases, entregables y criterios de salida |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Registro de decisiones de arquitectura (ADR) |
| [docs/TESTING.md](docs/TESTING.md) | Estrategia de pruebas y catálogo de escenarios |
| [docs/PERFORMANCE.md](docs/PERFORMANCE.md) | Presupuestos de rendimiento y metodología |
| [docs/SLICE12_BENCHMARKS.md](docs/SLICE12_BENCHMARKS.md) | Benchmarks verificados de Slice 12: frame Godot, escala Comb Sort y topes LOD |
| [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) | Qué no se reproduce y por qué |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Historial de cambios |

## Licencia

Código: por definir (probablemente MIT). Recursos: solo propios o CC0, registrados en `assets/LICENSES.md` cuando exista. Ningún recurso de Rockstar Games se distribuye ni se extrae.
