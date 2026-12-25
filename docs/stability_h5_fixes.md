# Estabilización previa al Hito 6

Base: `005c489f` (1688 comprobaciones). Esta rama: 1691. Las tres nuevas cubren los fallos 1 y 2.

## Resumen

| Síntoma | Causa real | Dónde se corrige | Estado |
|---|---|---|---|
| Pico de `124.93 ms` | Un solo tick lento, repetido por un monitor que se publica una vez por segundo | Sin cambio de código | No reproducido, origen del tick sin identificar |
| «subir tarda 2.08 s» | El jugador muerto podía abordar y arrastraba la cámara lenta de su muerte | `game_manager.gd`, `player_death.gd`, `ped_truce.gd` | Corregido |
| «la transmisión marca marcha atrás» | `reversing` se apagaba al pasar el límite de velocidad de reversa | `sedan_controller.gd`, `traffic_vehicle.gd` | Corregido |
| «el pie solo corrige la altura» | La prueba leía el hueso antes de que corriera el modificador de IK | `slice10c_checks.gd` | Corregido en la prueba, el IK era correcto |
| «la entidad más cercana está en nivel 2» | La prueba no garantizaba ninguna entidad cerca del jugador | `slice9c_checks.gd` | Ya corregido en `main` (`fe2a935`) |
| «Nacho señala…» (extra) | El lector de contactos usaba una lista guardada en el mismo cuadro | `contact_game_reader.gd` | Corregido |

## Pico de 124.93 ms

`Performance.TIME_PHYSICS_PROCESS` se publica aproximadamente una vez por segundo con el máximo del último segundo. Un único tick lento se repite así en muchas muestras y desplaza `physics_p95_ms`.

| Medida | Ejecución del pico | Con un tick de 110 ms inyectado | Banco normal |
|---|---|---|---|
| `physics_p95_ms` (monitor) | 124.93 | 113.12 | 3.06 |
| p95 de ticks medidos uno a uno | 4.90 | 2.37 | — |
| Tick máximo | 116.56 | 112.76 | 2.69 |

La inyección reproduce la firma: el valor fue un tick aislado, no un p95 sostenido.

Se midieron los sospechosos y ninguno supera 11 ms una vez arrancado el juego:

- Subida de un `MultiMesh` por celda: 0.21 ms como máximo.
- `district_atmosphere_director.gd`: 2.63 ms como máximo.
- Cruce de celdas y distritos a 45 m/s: unos 8.1 ms.
- Modelos de personaje: 1.85 ms como máximo.
- `UAL1_Standard.glb`: 17.73 ms, una sola vez, al construir el primer personaje durante el arranque.

La compilación de shaders queda fuera: el banco corre sin ventana y no compila ninguno. Tampoco se ha medido con ventana, así que no se puede descartar un tirón de shaders en una partida real.

No se cambia código de juego sin una operación culpable medida, ni se toca el umbral o la métrica del banco. Si el pico vuelve, el dato útil es el tick máximo medido uno a uno, no `physics_p95_ms`.

## 1. «subir tarda 2.08 s»

No intervienen la puerta, el asiento ni la fricción. En CI un pandillero mató al jugador durante la prueba. `_enter_vehicle` no comprobaba si estaba muerto, y la secuencia corría a la escala de tiempo reducida de la muerte (0.40): 2.55 s frente a 1.05 s con el jugador vivo.

Había además un fallo de juego: si el jugador revivía con `revive()`, `end_slowmo` salía antes de tiempo y la partida se quedaba en cámara lenta.

- `game_manager.gd`: un jugador muerto no puede abordar.
- `player_death.gd`: `end_slowmo` restaura siempre la escala de tiempo.
- `ped_truce.gd`: las pruebas de abordaje, pies y conducción corren con los peatones en tregua, que termina con la propia prueba.

## 2. «la transmisión marca marcha atrás»

No es un rebote alrededor de 0 m/s. La misma condición cortaba el motor al llegar al límite de reversa (8.0 m/s) e indicaba la marcha. Al pasarse un poco del límite (−8.1 m/s en CI), el coche seguía yendo hacia atrás con `reversing` en falso. En la medición, 26 ticks lo hacían antes del arreglo y ninguno después.

Ahora `reversing` depende del pedal y el límite solo corta el empuje. La fuerza aplicada no cambia.

## 3. «el pie solo corrige la altura»

El solver ya corrige altura y orientación. Los modificadores de esqueleto corren después de `_process`, y sus poses solo son válidas mientras dura la modificación. Leído fuera, el pie mostraba 0.0273 m de desvío lateral. Leído en `modification_processed`, 0.0000 m. La prueba espera ahora esa señal, con la misma tolerancia.

## 4. «la entidad más cercana está en nivel 2»

El director de simulación no tiene histéresis y vuelve a leer la posición del jugador en 0.15 s como máximo tras un salto. El nivel 2 era correcto: no había nadie cerca. El único fallo registrado corrió sobre `94ce856`, anterior a `_bring_one_near` (`fe2a935`), que coloca una entidad cerca antes de medir. Esta rama no cambia nada aquí.

## 5. Nacho sin baliza (extra)

`AiScheduler.nodes()` guarda la lista de cada grupo durante un cuadro. Si el tráfico sorteado no tenía ninguna berlina, el contacto creaba una de reserva y volvía a preguntar en el mismo cuadro, con la lista vieja. `contact_game_reader.gd` lee ahora el grupo vivo. Se consulta a 10 Hz, no en cada cuadro.

La prueba retira de la calle las berlinas sorteadas para ejercitar siempre este caso y después las devuelve.

## Validación local

- `slice2_smoke.gd`: 5 pasadas consecutivas en serie, 1691 comprobaciones y 0 fallos en cada una.
- `perf_bench.gd`: 3 pasadas sin ventana. Tick máximo de 2.78 ms, `physics_p95_ms` máximo de 3.49, p95 de cuadro de 6.90 ms y ningún cuadro por encima de 13.33 ms.
