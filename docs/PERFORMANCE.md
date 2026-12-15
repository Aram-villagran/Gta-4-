# PERFORMANCE — Presupuestos y metodología

> Estado actual (2026-12-05): **P1 medido en Debug y Release.** Existen capturas Tracy reales en ambos perfiles, el contador de asignaciones confirma cero reservas en el paso de simulación, y la escena física de P1 cumple CCD y presupuesto de simulación en Release. La escena visual es de depuración (13 cuerpos, vista cenital) y sus FPS no representan un juego completo.

## 1. Presupuestos por frame (60 Hz)

| Categoría | Presupuesto | Nota |
|---|---|---|
| Frame total p99 | ≤ 16,6 ms | A 60 Hz |
| Simulación CPU p99 | ≤ 8 ms | Block 01: ≤ 4 ms |
| Física | ≤ 3 ms | 200 cuerpos, 100 contactos activos |
| IA + tráfico | ≤ 2 ms | Con LOD escalonado |
| Animación | ≤ 1,5 ms | Blending + IK básico |
| Extracción de render | ≤ 1 ms | Sin asignaciones |
| Streaming | ≤ 1 ms de CPU por frame | I/O en otro hilo |
| Hitch al cargar celda | ≤ 16 ms | Medido como frame > 1,5× presupuesto |

## 2. Memoria

| Categoría | Presupuesto |
|---|---|
| RSS total escena activa | ≤ 2 GB |
| Mallas + texturas de celdas activas | ≤ 1 GB |
| Audio decodificado | ≤ 256 MB |
| Simulación (entidades, física) | ≤ 128 MB |

## 3. Escala objetivo

| Entidad | Cantidad a 60 fps |
|---|---|
| Vehículos simulados plenamente | 40 |
| Vehículos con LOD reducido | 60 |
| Peatones simulados plenamente | 80 |
| Peatones con LOD reducido | 220 |
| Objetos dinámicos | 100 |

## 4. Metodología

- **Tracy** para CPU, GPU y memoria; zonas nombradas por sistema.
- Medición sobre 5 minutos de escenario fijo, con semilla y cámara deterministas.
- Reportar p50, p95 y p99; la decisión se toma con p99.
- Comparación siempre contra el último resultado aceptado (benchmarks históricos).
- Mediciones en tres perfiles: mínimo (4 núcleos, iGPU), objetivo (8 núcleos, GPU media) y alto.

## 5. Reglas del camino caliente

- Cero asignaciones dinámicas en el paso de simulación (verificado por contador).
- Sin búsquedas en `std::map`/unordered en bucles por entidad; arrays compactos.
- Sin logs con formato en release salvo nivel error.
- Sin acceso al reloj de pared dentro de la simulación.

## 6. Registro de benchmarks

| Fecha | Build | Escenario | Frame p99 | Sim p99 | Memoria | Notas |
|---|---|---|---|---|---|---|
| 2026-12-05 | Debug, MSVC 14.44 | Sandbox ventana, 4.096 partículas por paso, 6,46 s | 5,45 ms | — (zona `frame update`: media 7 µs, máx. 0,91 ms) | — | Tracy 0.15.0: 5.079 frames, 10.514 zonas; sin VSync; no representativo de release |
| 2026-12-05 | Release, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 | — | 0,344 ms (media 0,037; p50 0,002) | — | S-14; escena de caída con cuerpos durmiendo tras asentarse |
| 2026-12-05 | Debug, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 | — | 6,401 ms (media 0,744) | — | S-14; aserciones activas y sin optimizar, no apto para presupuesto |
| 2026-12-05 | Release, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 (repetición) | — | 0,618 ms (media 0,057; p50 0,001) | — | S-14; variación normal entre ejecuciones; sigue bajo el presupuesto de 4 ms |
| 2026-12-05 | Release, MSVC 14.44 | Escena visual P1: 13 cuerpos, 8 s, Tracy 0.15.0 | 4,626 ms (p99; media 1,671; máx. 441,9 ms por arranque) | `scene step` media 1,97 µs, máx. 0,254 ms | — | 5.160 frames; sin VSync; zona única `scene step`; FPS 529–749 |
| 2026-12-05 | Release, MSVC 14.44 | Block 01 en ventana, 10,56 s, Tracy 0.15.0 | 3,584 ms (p99; mediana 1,128; media 1,375; máx. 258,4 ms por arranque) | `block01 step` media 6,98 µs, máx. 1,45 ms; `vehicle update` media 19,2 µs, máx. 67,4 µs | — | 7.676 frames, 8.281 zonas, 606 pasos de 60 Hz; sin VSync; ~727 FPS; incluye ventana y presentación |

**S-15 (cámara, 30 min):** 108.000 pasos de actualización y raycast; penetración máxima 0,0000 m, 0 violaciones > 5 cm. No es una métrica de frame; valida el criterio de seguridad de cámara de TESTING §4.

**P2 (vehículo):** los cuatro casos `[vehicle]` tardan 0,25–0,50 s por caso en CTest (Release y Debug respectivamente, 0,38–0,50 s en Debug). Ese tiempo incluye la inicialización de Jolt y del mundo, así que **no** es un costo por paso. El controlador añade 4 raycasts y 4 evaluaciones de neumático por paso; el costo debe medirse con Tracy antes de usarlo para decisiones (ver KNOWN_LIMITATIONS).

**P2.4 (daño y cámara):** el daño añade una lectura de punto local y una suma por contacto (O(1), sin asignaciones) y la cámara de conducción un raycast por paso, el mismo ya medido en `FollowCamera`. Los siete casos `[damage]`, `[interaction]` y de cámara de conducción tardan 0,28–0,72 s por caso en CTest, también dominados por la inicialización del mundo.

**P2.5 (Block 01):** `Block01::update` compone un paso de Jolt con 6 cajas estáticas y 4 cuerpos dinámicos, 4 raycasts de rueda, 1 raycast de cámara y, solo mientras el peatón considera al coche una amenaza, 1 raycast de línea de visión. Medido con `AllocationProbe` en `--block01-metrics`: **0 asignaciones y 0 liberaciones** en 351 pasos de conducción, frenada y salida. Tiempos: el caso `[pedestrian]` de 100 semillas (unas 70.000 actualizaciones de mundo) tarda **0,80 s en Release** y **18,9 s en Debug**; los tres casos `[block01]` y la regla de cede, 0,003–0,22 s cada uno; el banco completo, **0,66 s en Debug**. El coste de la evitación queda concentrado en un test de escenario, no en el paso de frame. La ventana `--block01` corre a ~740 FPS sin VSync en Debug con 10 cuerpos.

**Medición Tracy del vehículo (cierra el pendiente de P2.3):** captura Release de 10,56 s sobre `--block01` en ventana (7.676 frames, 606 pasos de 60 Hz, 8.281 zonas). `vehicle update` — 4 raycasts, suspensión, 4 neumáticos y tren motriz— cuesta **19,2 µs de media y 67,4 µs de máximo** por paso, muy por debajo del presupuesto de 4 ms de simulación; el frame completo queda en p99 3,58 ms (mediana 1,13 ms). Dos observaciones para P3: el coste se paga aunque el coche esté aparcado (no hay LOD de simulación, ADR-0009 pendiente) y 20 vehículos IA costarían ~0,38 ms por paso, un 10 % del presupuesto.

**P3.3 (flota de tráfico):** el banco `--traffic-metrics` mide el reloj de pared solo alrededor de `TrafficFleet::update`, que incluye los veinte `VehicleController`, el IDM, el seguidor de carril y una única `PhysicsWorld::step`. En Release el coste es **77,5 µs por paso** en la recta y **104,0 µs por paso** en el anillo (20 coches, 36.000 pasos cada escenario); en Debug, 2,94 y 3,02 ms porque las aserciones y la ausencia de optimización encarecen tanto el controlador como el `PhysicsWorld::step` de Jolt. Con veinte coches y en Release el coste queda en torno al **5 % del presupuesto de 2 ms de IA y tráfico** y muy por debajo del de simulación; en Debug ya se sale de ese presupuesto, como el resto de medidas sin optimizar. La cifra es de reloj de pared, no un perfil Tracy, y no incluye el libro de cuentas del banco (distancias entre las 190 parejas), que se mide fuera de la región cronometrada. El coste del anillo es mayor porque los coches cambian de carril en cada nodo y pasan por más estados de contacto. Sigue pendiente un perfil Tracy de la flota con zonas por sistema.

## 7. Procedimiento ante regresión

1. Reproducir con la misma semilla y perfil.
2. Localizar la fase con Tracy; no adivinar.
3. Comparar con el commit anterior (bisect si es necesario).
4. Corregir la causa, no el síntoma.
5. Registrar la medición posterior y la decisión.

## 8. Slice 12: benchmarks consolidados (commit `6af971c`)

Fuente verificada: [SLICE12_BENCHMARKS.md](SLICE12_BENCHMARKS.md) (incluye el merge de PR #5 `6775bce`).

### 8.1 Frame Godot (`perf_bench.gd`, headless)

| Métrica | Resultado | Presupuesto |
|---|---|---|
| Física CPU media / p95 | **3,63 ms / 4,23 ms** | ≤ 7,80 ms |
| Frame total p95 | **6,91 ms** | ≤ 11,11 ms (90 FPS) |

Cumple los objetivos de 60, 75 y 90 FPS por el criterio p95 del frame.

### 8.2 Escalabilidad de tráfico (`traffic_scale_probe.gd`, 120 ticks/muestra)

`LaneLeaderIndex` pasó de insertion sort $O(N^2)$ a **Comb Sort** $O(N \log N)$ sin asignaciones (arrays prealocados):

| N | Insertion sort | Comb Sort $O(N \log N)$ | Mejora |
|---|---|---|---|
| 10 | 40,16–62,93 µs | **21,95–22,26 µs** | ~2,3× |
| 40 | 306,87–362,83 µs | **140,29–198,54 µs** | ~2,1× |
| 100 | 1713,39–1882,32 µs | **394,38–632,28 µs** | ~3,5× |
| 200 | 5966,47–6377,24 µs | **1215,05–1485,45 µs** | **~4,5×** |

Topes LOD activos impuestos por `TrafficLodTierSolver`: **40 FULL + 60 SIMPLIFIED** (los mismos de la escala objetivo de §3), con histéresis de distancia 55/62 m, 130/142 m y 240/255 m entre niveles.

### 8.1 Actualización Slice 13B y Paridad C++20 (`b68bb61` / `7811748`)

- Física CPU tras activar `TrafficLodActuator` en `traffic_fleet.gd`: **3,57 ms** media / **3,85 ms** p95 (≤ 7,80 ms), con **16/60** ruedas activas en la muestra de `perf_bench.gd`.
- Frame total: **6,91 ms** p95 (≤ 11,11 ms, 90 FPS).
- Paridad C++20 en `liberty_core` (`sim_allocs == 0`): `liberty::traffic::TrafficLodSolver` (topes **40 FULL + 60 SIMPLIFIED**) e `liberty::traffic::IntersectionPreemptionFsm` (`ALL_RED_CLEARANCE` de **1,50 s**), con **96/96** tests en CTest Release.
