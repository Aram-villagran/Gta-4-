# TESTING — Estrategia y escenarios

> Regla: un sistema no está terminado porque funciona una vez. Está terminado cuando sus escenarios pasan de forma reproducible y sus métricas están dentro de presupuesto.

## 1. Pirámide

| Nivel | Qué prueba | Herramienta | Frecuencia |
|---|---|---|---|
| Unitarias | Matemáticas, modelos, serialización, ECS | Catch2 | Cada commit |
| Integración | Interacción entre dos o más subsistemas | Arnés propio | Cada commit / nightly |
| Escenarios de comportamiento | El mundo completo en condiciones controladas | Ejecutor determinista con semilla | Nightly |
| Rendimiento | Presupuestos de frame, sim, memoria y streaming | Tracy + benchmarks | Nightly y antes de cada gate |
| Regresión | Comparación con resultados históricos | Golden hashes y métricas | Cada PR |

## 2. Arnés determinista

- Escenario declarativo: mundo, entidades, semilla, secuencia de entradas, duración.
- Ejecución a paso fijo; sin reloj de pared.
- Salida: hash de estado a intervalos, métricas y trazas de eventos.
- Comparación contra un resultado de referencia almacenado.

## 3. Catálogo de escenarios (Módulo 49)

| ID | Escenario | Mide | Umbral inicial |
|---|---|---|---|
| S-01 | Vehículo en calle recta | Velocidad, consumo, estabilidad | Curva del modelo ±5 % |
| S-02 | Frenada ante obstáculo | Distancia, tiempo, respuesta | 50 km/h → 12 m ±1 |
| S-03 | Colisión vehículo-vehículo | Impulsos, daño, eventos | Sin penetración; daño monótono |
| S-04 | Peatón cruza avenida | Tiempo, evitación, semáforo | ≥ 95/100 semillas |
| S-05 | Vehículo golpea peatón | Ragdoll, restitución, eventos | Sin atravesar geometría |
| S-06 | Peatón recupera equilibrio | Ángulos, tiempo de recuperación | Según fase (ver §4) |
| S-07 | Testigo presencia delito | Detección, decisión, denuncia | Tiempo registrado y reproducible |
| S-08 | Policía recibe denuncia | Asignación, ruta, llegada | Sin aparición instantánea |
| S-09 | Patrulla persigue | Seguimiento, frenada, colisiones | Sin colisión no resuelta |
| S-10 | Jugador entra a edificio | Transición exterior/interior | Sin discontinuidad de estado |
| S-11 | Conducción a otro distrito | Streaming, LOD, hitches | Hitch ≤ 16 ms |
| S-12 | Descarga/carga de recursos | Memoria, orden de liberación | Sin handles colgantes |
| S-13 | Esfera a 150 km/h contra pared de 5 cm | Tunneling con CCD | 100/100 sin atravesar (P1) |
| S-14 | 200 cuerpos sobre suelo, 600 pasos | Tiempo de simulación | p99 ≤ 4 ms en Release (P1) |
| S-15 | Recorrido de cámara de 30 min entre pilares | Penetración de cámara en obstáculos | Máximo 5 cm; medido 0,0000 m y 0 violaciones (P1) |

## 4. Criterios de Block 01

| # | Criterio | Umbral |
|---|---|---|
| 1 | 0–100 km/h | 8,5 s ± 0,5 |
| 2 | Frenada 50 km/h | 12 m ± 1 |
| 3 | Radio de giro estacionario | ± 5 % del modelo |
| 4 | Peatón evita coche | ≥ 95/100 semillas |
| 5 | Sin tunneling a 150 km/h | 100/100 |
| 6 | Cámara sin penetrar > 5 cm | 30 min de recorrido |
| 7 | Determinismo | Hash idéntico a 60 s |
| 8 | Simulación p99 | ≤ 4 ms |

Los umbrales 1–3 se calibran con EV-E-001/002/003 contra capturas del original legítimo; hasta entonces son objetivos de diseño, no de fidelidad.

### 4.1 Procedimiento de las métricas de vehículo (P2)

Escenario común a las tres métricas: suelo plano 500×500 m, vehículo colocado a la altura de apoyo (`r_rueda + recorrido_suspensión + media_altura`), 180 pasos de asentamiento con entrada nula, paso fijo de 1/60 s y bancada `liberty_sandbox --vehicle`.

| Métrica | Entrada | Medición | Objetivo |
|---|---|---|---|
| 0–100 km/h | Acelerador 1,0 desde reposo | Primer paso con `speed_kmh ≥ 100` | 8,5 s ± 0,5 |
| Frenada 50 km/h | Acelerar a fondo hasta 50 km/h, después freno 1,0 | Desplazamiento en Z hasta `speed_kmh ≤ 0,5` | 12 m ± 1 |
| Radio de giro | Volante 1,0; velocidad objetivo 0,5 m/s sostenida con acelerador proporcional | Arco recorrido por el eje trasero entre los pasos 240 y 420 dividido por el giro acumulado de rumbo | ± 5 % del modelo |

**Modelo de referencia del radio.** Bicicleta cinemático sobre el eje trasero: `R = batalla / tan(δ)`, con `batalla = 2,60 m` y `δ = 0,60 rad` → **3,80 m**. El ángulo `δ` es el comandado al eje (el que recibe el volante), no el de una rueda concreta: el controlador aplica Ackermann, de modo que la rueda interior gira más y la exterior menos, y la trayectoria del eje corresponde al ángulo medio geométrico.

Condiciones de validez de la medida: cuatro ruedas en contacto, sin deriva de chasis no nula (`v_lat ≈ ω·batalla/2`, giro sin deslizamiento), y velocidad estable durante la ventana de medida (variación < 10 %). Si el vehículo se vuelve inestable, la métrica se registra como `not_measured`; no se promedia una trayectoria que diverge.

### 4.2 Procedimiento de daño y transiciones (P2.4)

**Zonas de daño.** Un impacto aporta `severidad × 0,5` a una zona, con
`severidad = (v_cierre − 2) / 20` acotada a [0, 1]; dos golpes a 22 m/s saturan la zona. La zona se deduce del punto de contacto en el marco local del chasis: `z ≥ 1` con `|x| ≤ 0,45` → motor; `z ≥ 1` → frontal; `z ≤ −1` → trasera; `x ≥ 0,7` → derecha; `x ≤ −0,7` → izquierda. Efectos: par × (1 − 0,75·motor), ángulo de dirección × (1 − 0,60·frontal), desvío `0,10·(derecha − izquierda)` rad y adherencia por rueda × (1 − 0,35·eje) × (1 − 0,40·lado), con suelo 0,30.

Escenario `liberty_sandbox --vehicle-damage`: suelo plano, pared a 40 m del morro y acelerador a fondo; el aviso de contactos de Jolt alimenta el daño. Criterio de salida: impacto registrado y daño total > 0. Referencia medida: 58,1 km/h → frontal 0,35, `steer_scale = 0,79`.

**Entrada/salida.** La puerta es el punto del costado izquierdo a `−(vía/2 + 0,45)` en X y 0,20 m hacia el morro, con la altura tomada por raycast vertical al suelo. `can_enter` exige estar a ≤ 2 m en horizontal y en vertical. Al entrar, la cápsula sale de la simulación (`set_body_active(false)`) y no se mueve aunque corran los pasos; al salir se recoloca en la puerta con el centro a `0,90 m` del suelo y velocidad nula.

Criterio de salida de la fase: error horizontal al salir **< 2 cm** y vertical < 5 cm tras un paso. Tests `interaccion: entrar y salir del vehiculo` y `interaccion: no se entra desde lejos`.

**Cámara de conducción.** Debe quedar detrás del vehículo (para `rumbo = 0`, en −Z), a la distancia pedida, y acercarse si hay geometría en la línea. La guiñada sigue al rumbo con retardo acotado: en un paso de 1/60 s no puede copiar un giro de 90°. Tests `camara: arranca detras del vehiculo`, `camara: la pared detras acerca la camara` y `camara: la guinada sigue al vehiculo con retardo` (tag `[camera]`).

### 4.3 Procedimiento de Block 01 (P2.5, M1)

Escena `liberty::game::Block01`: calle a lo largo de +Z con calzada de 8 m, aceras de 3,2 m, fachadas de 7 m de ancho y suelo de seguridad; coche aparcado en el carril derecho en `z = −14`, jugador junto a la puerta, un peatón que cruza en `z = 6` y otro que camina por la acera. El `update` de la escena es el único que llama a `PhysicsWorld::step`.

**Evitación del peatón (criterio 4).** Escenario `tests/test_pedestrian.cpp` (tag `[pedestrian]`): suelo plano, peatón con ruta {(−5,4; 6), (5,4; 6)} y coche lanzado a una velocidad entre 15 y 70 km/h desde `z = −20 − (semilla mod 5)`, sin entrada de acelerador; 100 semillas y 1.800 pasos como máximo por semilla. El peatón considera amenaza a un vehículo a ≤ 26 m que se acerque a ≥ 0,5 m/s, con línea de visión libre y tiempo hasta el choque < 3 s; reanuda solo cuando la amenaza desaparece con 5 s de holgura (histéresis). Se considera éxito si en ningún paso el OBB del coche se solapa con la cápsula del peatón y este completa el cruce después de que el coche pase. Medido: **100/100 semillas**, distancia mínima centro a centro 2,09 m (en el banco `--block01-metrics`, 5,92 m).

**Flujo de la manzana (M1).** Test `block01: entrar, conducir y salir`: 60 pasos de asentamiento, entrar, acelerar 2 s (más de 5 m recorridos), frenar hasta ≤ 1 km/h, comprobar que la cámara queda detrás del coche, salir y exigir error horizontal < 2 cm respecto a la puerta. Test `block01: la manzana es reproducible paso a paso`: dos ejecuciones del mismo guion (andar, entrar, acelerar girando, frenar, salir) producen estado idéntico. Tag `[block01]`.

**Banco `--block01-metrics`.** Desde el aparcamiento acelera a fondo hasta pasar el cruce y después frena y sale. Criterios: 0–50 km/h < 6 s, el peatón cede el paso, distancia mínima al peatón > 1 m, coche parado (|v| ≤ 1 km/h) y error de salida < 2 cm. Referencia medida: **3,92 s**, cede, **5,92 m**, error **0,004 m**; devuelve 0.

**Captura Tracy.** Con `tracy-capture -o block01.tracy -s 10 -f` grabando y `liberty_sandbox --block01 --window-seconds 13` en Release, el export contiene las zonas `block01 step` y `vehicle update`; referencia medida (2026-12-05): 7.676 frames, 606 pasos, `vehicle update` 19,2 µs de media.

**Vista de depuración.** `--block01` abre una vista cenital en SDL3 (18 px/m) centrada en el jugador o en el coche, con WASD o flechas para moverse, E para entrar o salir y ESC para cerrar. Es una herramienta de inspección, no un renderizador 3D: la limitación queda registrada en KNOWN_LIMITATIONS.

### 4.4 Procedimiento de la red viaria (P3.1)

`liberty::game::RoadNetwork` es un grafo 2D en el plano XZ: nodos con posición y carriles rectos de nodo a nodo con desplazamiento lateral, longitud y límite de velocidad. Las consultas (`point_at`, `point_at_offset`, `heading_at`) no asignan memoria y la red no tiene estado global, así que dos redes construidas igual son idénticas bit a bit.

**Geometría del carril.** Test `red: carril recto con longitud y puntos acotados`: un carril de 40 m da longitud 40, el punto medio cae en el punto medio geométrico y `point_at` acota `s` fuera de rango a los extremos; `point_at_offset` con +2 m se desplaza al lado izquierdo. Test `red: el desplazamiento negativo queda a la derecha`: un carril hacia +X con desplazamiento −1,75 m queda en `y = −1,75` y su rumbo es π/2.

**Conexiones.** Test `red: solo se conectan carriles contiguos`: conectar un carril consigo mismo o con otro que no empieza donde termina el primero devuelve falso y no modifica la lista; conectar dos contiguos añade exactamente una transición.

**Manzana en cruz.** Test `red: la manzana en cruz tiene cuatro accesos`: `make_cross(40)` produce 5 nodos y 8 carriles (ida y vuelta por brazo, por la derecha); 4 carriles tienen continuación recta y 4 son de salida sin continuación; los 8 rumbos coinciden con la dirección geométrica y cada carril mide 40 m; los dos sentidos del brazo norte van separados 3,5 m. Tag `[road]`, prefijo `red:`.

Resultado medido (2026-12-05): 4 casos nuevos, 42 aserciones, **66/66 tests** en Debug y Release.

### 4.5 Procedimiento del seguimiento de carril (P3.2)

`liberty::game::LaneFollower` convierte la pose del vehículo en mando `VehicleInput` para el `VehicleController` real: proyecta la posición sobre el carril actual (progreso y error lateral), elige un punto de mira por delante según la velocidad (4 m + 0,8 s·v, acotado a [4, 14] m), gira hacia él por persecución pura con error de rumbo, suaviza la dirección a 8 s⁻¹ y ajusta acelerador o freno contra el límite del carril. Al superar el final del carril pasa al primero de sus continuaciones.

**Seguimiento recto y transición.** Test `carril: sigue el carril recto y pasa al siguiente`: en la manzana en cruz, coche alineado en el carril norte desde 8 m; debe pasar al carril de continuación con desviación lateral < 0,9 m y quedar sobre la línea del brazo sur (x = −1,75 ± 0,6 m).

**Corrección lateral.** Test `carril: corrige un desplazamiento lateral inicial`: arranque 1,2 m a la izquierda del eje; error inicial > 0,9 m y, tras 4 s, < 0,3 m.

**Límite de velocidad.** Test `carril: respeta el limite de velocidad del carril`: carril recto de 220 m con límite 8 m/s; en 10 s no supera 9,5 m/s y termina a 8 ± 1 m/s. Test `carril: el limite externo prevalece sobre el del carril`: con límite de carril 13,9 m/s y `set_speed_limit_override(5)`, el objetivo es 5 m/s y la velocidad final queda a 5 ± 1 m/s.

**Banco `--lane-metrics`.** Ejecuta los tres escenarios anteriores sin ventana. Criterios: desviación máxima < 0,9 m y cruce alcanzado; error inicial > 0,9 m corregido a < 0,3 m; máximo < 9,5 m/s y final a 8 ± 1 m/s. Referencia medida (2026-12-05, idéntica en Debug y Release): desviación máxima **0,00 m** con cruce en **4,35 s**; corrección de **1,20 m a 0,08 m**; límite 8 m/s con máximo **7,98 m/s** y final **7,98 m/s**; devuelve 0.

Resultado medido: 4 casos y 10 aserciones nuevos, **70/70 tests** en Debug y Release.

### 4.6 Procedimiento del tráfico (P3.3)

`liberty::game::IdmModel` calcula la aceleración con el Intelligent Driver Model y `liberty::game::TrafficFleet` lo combina con `LaneFollower` sobre el vehículo real. En cada paso la flota calcula todos los mandos con el estado previo, actualiza todos los vehículos y avanza la física una sola vez: el resultado no depende del orden de los coches. El líder es el más cercano por delante a lo largo de la ruta (mismo carril o continuaciones, hasta 8 saltos) y la separación que consume el IDM es la de ruta menos 4 m.

**Modelo de seguimiento.** Test `trafico: idm acelera sin lider y frena cerca de uno`: sin líder la aceleración a 0 m/s supera 1,4 m/s² y decrece con la velocidad; a 10 m/s con separación libre 18,7 m y misma velocidad del líder el resultado es ≈0 (equilibrio); con separación 3–4 m frente a un líder a 2 m/s frena más de 2 m/s²; con separación nula devuelve la frenada máxima (≤ −7,9 m/s²).

**Estabilidad de la separación.** Test `trafico: un seguidor estabiliza la separacion`: dos coches en un carril de 10 km, el de cabeza a 100 m y el seguidor a 20 m, sin velocidad inicial. Tras 240 s de rodaje se mide 60 s: la separación libre al líder debe ser finita y de media > 10 m, su variación (máximo − mínimo)/media < 20 % y el coche de cabeza debe circular a más de 10 m/s; la distancia entre centros nunca baja de 2 m.

**Flujo con giros.** Test `trafico: veinte coches en el anillo circulan sin colisiones`: 20 coches (5 por carril) en el anillo de 100 m de lado durante 90 s; la distancia entre centros de cualquier pareja supera 2 m, la velocidad media tras el arranque supera 3 m/s y se registran al menos 40 cambios de carril (los giros de fin de carril se resuelven sin detenerse).

**Banco `--traffic-metrics`.** Dos escenarios de 10 minutos simulados sin ventana: veinte coches en una recta de 20 km (separación mínima entre centros > 2 m, oscilación de la separación en el último minuto < 25 %, velocidad media > 8 m/s) y veinte coches en el anillo (separación mínima > 2 m, velocidad media > 2 m/s, al menos 80 cambios de carril). Referencia medida (2026-12-05, idéntica en Debug y Release): recta con separación mínima entre centros **19,78 m**, separación libre en régimen **48,58 m**, oscilación **4,2 %** y **13,41 m/s** de media; anillo con separación mínima **14,35 m**, **7,60 m/s** de media y **924** cambios de carril; devuelve 0.

Resultado medido: 3 casos y 15 aserciones nuevos, **73/73 tests** en Debug y Release.

## 5. Criterios por fase para el ragdoll

| Subfase | Criterio medible |
|---|---|
| Pasivo | El cuerpo colisiona y se asienta sin penetraciones > 2 cm |
| PD | Alcanza poses objetivo con error articular < 10° |
| Equilibrio | Permanece de pie ante empujón lateral de referencia en ≥ 70 % |
| Recuperación | Se levanta desde caída en ≥ 80 % de intentos |
| Protección | Ante impacto frontal simulado, reduce exponencialmente el riesgo de "golpe en cabeza" según configuración |

## 6. Captura de referencia del original

- Copia legítima, sin eludir protecciones.
- Captura a 60 fps con timestamps; medición por conteo de frames y referencias de calzada.
- Cada medición se registra en EVIDENCE.md con condiciones completas.
- Prohibido extraer o redistribuir recursos; el análisis es de comportamiento.

## 7. Gates de CI

1. Compilación limpia en Windows (MSVC) sin warnings nuevos.
2. Unitarias al 100 % en verde.
3. Escenarios de núcleo en verde.
4. Presupuestos de PERFORMANCE.md sin regresión > 10 %.
5. Determinismo: hash de referencia sin cambios no justificados.
6. Documentación actualizada en el mismo PR que el cambio.

## 8. Convenciones del arnés (P0 en adelante)

- **Nombres de test solo ASCII.** CTest pasa los filtros en la página de códigos ANSI de Windows, mientras Catch2 registra los nombres en UTF-8; un nombre con acentos o `ñ` nunca coincide y el test aparece como fallido aunque exista. Convención: `sistema: comportamiento en minusculas sin acentos`, p. ej. `reloj: respeta el maximo de pasos y descarta tiempo`.
- **Prefijo de sistema + tag:** cada caso lleva un prefijo (`reloj:`, `jobs:`, `arena:`, `pool:`, `eventos:`, `determinismo:`, `fisica:`, `jugador:`, `camara:`, `vehiculo:`, `danio:`, `interaccion:`, `transmision:`, `neumatico:`, `peaton:`, `block01:`, `red:`, `carril:`, `trafico:`, `asignaciones:`) y un tag Catch2 (`[time]`, `[jobs]`, `[memory]`, `[events]`, `[determinism]`, `[physics]`, `[player]`, `[camera]`, `[vehicle]`, `[damage]`, `[interaction]`, `[drivetrain]`, `[tire]`, `[pedestrian]`, `[block01]`, `[road]`, `[lane]`, `[traffic]`).
- **Ejecución actual:** 73 tests registrados vía `catch_discover_tests`; se ejecutan con el preset de test de CMake o `ctest --test-dir out/build/windows -C Debug --output-on-failure`.
- **Física:** los tests que usan `PhysicsWorld` requieren `Joltd.dll`/`Jolt.dll` junto al ejecutable; CMake lo copia. Los nombres siguen siendo ASCII aunque el contenido hable de física.
- **Sin warnings nuevos:** el build usa `/W4 /permissive-`; un `[[nodiscard]]` descartado (C4834) cuenta como warning y se corrige en el mismo cambio.
- **Asignaciones:** `AllocationProbe` mide el delta del contador global. El sandbox headless falla con código 2 si el paso de simulación asigna memoria.
- **Cámara de 30 minutos:** `liberty_sandbox.exe --camera-stress` recorre 108.000 pasos con 12 pilares y devuelve código 3 si detecta penetraciones > 5 cm. El hash de posición permite comparar Debug, Release y repeticiones.

## 9. Captura de Tracy (P0)

1. Arrancar `liberty_sandbox.exe --window-seconds 6` con el cliente Tracy 0.15.0 compilado en el binario.
2. Antes de arrancar el sandbox, ejecutar el grabador oficial de la misma versión: `tracy-capture.exe -o capture.tracy -s 10 -f`.
3. Exportar con `tracy-csvexport.exe capture.tracy`; el CSV debe contener `JobSystem::parallel_for`, `EventBus::dispatch` y `frame update`.
4. Exportar frames con `tracy-csvexport.exe -F capture.tracy` y registrar p50/p95/p99 en PERFORMANCE.md.
5. La captura de P0 (2026-12-05) dio 5.079 frames y 10.514 zonas sobre build Debug, sin VSync; repetir en release antes de usar los tiempos para decisiones.
