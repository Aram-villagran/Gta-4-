# Auditoría de estabilidad: ciclo de vida de nodos y temporización

- **Fecha**: 2026-12-23.
- **Base**: `origin/main` en `df5f0b3` (PR #66, 1346 comprobaciones).
- **Alcance**: `scripts/world/`, `scripts/traffic/` y `scripts/pedestrian/`, más los módulos de vehículos, combate y policía de los que dependen.
- **Método**: lectura completa de los tres directorios, una segunda lectura que intentó refutar cada hallazgo, y comprobación en ejecución de los corregidos.

Cada hallazgo lleva su nivel de confirmación:

- **[EJECUCIÓN]**: hay una prueba que falla con el código anterior y pasa con el nuevo, o una medición antes y después.
- **[CÓDIGO]**: el recorrido completo está trazado en el código, pero no se ha reproducido.

## 1. `previously freed` en `stream_probe.gd`

**El streaming no era la causa.** `city_streaming.gd`, `chunk_batch_queue.gd` y `render_optimizer_batch.gd` no dejan referencias colgadas: en cinco vueltas de punta a punta de la ciudad, el censo de nodos es idéntico en cada vuelta y hay 0 huérfanos, también con el código anterior.

La referencia caducada era el coche de la propia sonda [EJECUCIÓN]:

1. La sonda impone 33,3 m/s en un solo tick al empezar a rodar.
2. `CrashDamage` lee ese salto como un choque: 113 de daño, y la salud baja a −13.
3. El coche arde, explota y queda como chatarra. `VehicleHealth` la libera 20 s después.
4. Eso cae en la vuelta 3. `_car` queda colgando y la sonda falla en cada cuadro.

**Corrección**: la sonda llama a `VehicleExtras.reset_impact()` antes de imponer la velocidad y empieza cada vuelta con un coche vivo. Ahora da 5 vueltas y su veredicto incluye los nodos huérfanos. El informe se separó en `tools/stream_probe_report.gd` para respetar el límite de líneas por función.

**Resultado**: 5 vueltas, 0 `previously freed`, 0 huérfanos, RAM +0,0 MB entre la primera y la última.

**Límite**: esta medición es en headless. Los topes de milisegundos, los dibujos y la VRAM solo valen con ventana.

## 2. Ragdolls que llegaban a 6,0 s sin asentarse

**Causa** [EJECUCIÓN]: no era un cuerpo atrapado en la banqueta. Con el resto del cuerpo ya quieto, la cabeza entra en un ciclo sin fin entre la articulación del cuello y el suelo: gira a 2–8 rad/s y casi no se desplaza (menos de 0,3 m/s). El umbral de reposo es 2 rad/s, así que el cuerpo nunca se da por asentado. A veces ocurre lo mismo con un antebrazo.

**Corrección** en `ragdoll_rest.gd`: a partir de 1,5 s, la amortiguación angular de los huesos que casi no se desplazan crece hasta que el cuerpo se duerme. Un hueso que se mueve a más de 1 m/s conserva la suya, para no frenar un vuelo o un atropello. No cambian ni los umbrales de reposo ni el tope de 6 s ni la prueba.

| | Antes | Después |
|---|---|---|
| Ragdolls medidos | 2880 | 6144 |
| Llegan al tope de 6 s | 12 (0,42 %) | 0 |
| Tiempo máximo | 6,02 s | 4,60 s |

`slice8_npc_variety.gd` mide cuatro cuerpos por pasada, así que con la tasa anterior fallaba alrededor del 1,7 % de las veces.

## 3. Defectos corregidos

### Coches que se dañan sin chocar

| Defecto | Dónde | Efecto en el juego |
|---|---|---|
| El director reanuda un coche lejano fijando su velocidad de golpe [EJECUCIÓN] | `sim_director.gd` | Un coche en pánico perdía 24–44 de salud cada vez que el jugador volvía a acercarse. A la segunda, ardía y explotaba solo |
| El chorro de los bomberos daba 18 m/s de golpe a cualquier coche [EJECUCIÓN] | `fire_truck.gd` | El camión apagaba el coche (salud 50) y lo destruía en el tick siguiente (salud −3) |
| Mover un coche congelado se leía como un impacto [EJECUCIÓN] | `vehicle_extras.gd` | Los coches volvían de lejos sin capó ni puertas, con chispas y restos |

### Nodos que otro sistema despierta

| Defecto | Dónde | Efecto en el juego |
|---|---|---|
| El director reactivaba la física del rehén [EJECUCIÓN] | `sim_director.gd` | El escudo humano se iba andando y caía a través del suelo |
| El director movía el coche que el jugador dejó aparcado [EJECUCIÓN] | `sim_director.gd` | A más de 80 m, el coche robado se marchaba sin conductor |
| El coche aparcado reptaba con el freno de mano puesto [EJECUCIÓN] | `vehicle_access.gd` | Avanzaba hasta 18,7 m por minuto. A los 30 m dejaba de contar como aparcado y la IA se lo llevaba. Ahora la deriva es 0 en las 12 clases |
| La purga del director encendía la IA de la chatarra [EJECUCIÓN] | `sim_director.gd` | Un coche calcinado podía volver a circular |
| `set_physics_process(false)` antes de `add_child()` no tiene efecto [EJECUCIÓN] | `street_race.gd`, `roadblock.gd` | Los rivales salían de la parrilla y las patrullas del control se iban |
| Se podía subir a una patrulla del control [CÓDIGO] | `vehicle_access.gd` | Al bajar las estrellas se liberaba con el jugador dentro, que quedaba sin control |

### Estado sin conectar

| Defecto | Dónde | Efecto en el juego |
|---|---|---|
| Nadie descongelaba el coche guardado en el piso franco [EJECUCIÓN] | `vehicle_access.gd` | El coche no volvía a moverse en toda la partida |
| El piso franco y el taller dejaban al jugador a pie sin avisar a `GameManager` [EJECUCIÓN en el taller] | `game_manager.gd` | El asiento lo arrastraba de vuelta al coche |
| Morir al volante no soltaba el coche [EJECUCIÓN] | `game_manager.gd` | El jugador reaparecía en el hospital y el asiento lo devolvía al coche |
| Un coche aparcado se reciclaba si el jugador entraba en un interior [EJECUCIÓN] | `vehicle_access.gd` | Los interiores están 200 m por debajo de la calle y la distancia se medía en 3D: el coche ya no estaba al salir |
| El taller no se cerraba al reaparecer [EJECUCIÓN] | `mod_garage.gd` | «Salir del taller» se ofrecía en cualquier punto de la ciudad |
| Las puertas exteriores se dibujaban pero no respondían [EJECUCIÓN] | `chunk_builder.gd` | Ningún portal fuera del núcleo ofrecía el interfono |
| Las puertas del núcleo flotaban 1,05 m [CÓDIGO] | `facade_access.gd` | El desplazamiento vertical se sumaba dos veces |

### Referencias y nodos huérfanos

| Defecto | Dónde | Efecto en el juego |
|---|---|---|
| `is Node3D` se evaluaba antes que `is_instance_valid()` [EJECUCIÓN] | `traffic_fleet.gd` | `Left operand of 'is' is a previously freed instance` si un coche se libera dentro del mismo tick |
| La luz de la explosión dependía de un tween del coche [EJECUCIÓN] | `vehicle_health.gd` | Si el coche se liberaba antes de 0,5 s, la luz quedaba para siempre |
| El trazo del disparo dependía de un tween del oficial [EJECUCIÓN] | `police_officer.gd` | Igual, con una ventana de 0,08 s |

## 4. Hallazgos confirmados y no corregidos

Son funciones sin terminar o código sin uso. Ninguno provoca errores ni fugas, y conectarlos o borrarlos es una decisión de diseño.

### Funciones a las que el jugador no puede llegar

- `mod_garage.gd` `apply_upgrade()`: las tres mejoras de $200 no se pueden comprar. Además busca el coche en `player_vehicle`, grupo que queda vacío al entrar a pie: habrá que recordar el coche al entrar.
- `store_247.gd` `buy_snack()` y `smash_shelf()`: la nevera y los estantes no ofrecen interacción.
- `elevated_train.gd` `board()`: no hay forma de subir al tren.
- `witness_system.gd` `intimidate()`: intimidar al testigo solo lo asusta y no corta la llamada al 911.
- `tow_hook.gd`: la grúa engancha un coche aparcado pero apenas lo arrastra (0,55 m en 8 s con 9000 N en el código anterior, 1,84 m ahora), porque nadie le quita el freno de mano.
- `traffic_fleet.gd` `_update_preemption()`: las ambulancias y los bomberos no cambian los semáforos, solo la policía.

### Solvers sin conectar

- `district_economy_solver.gd`: `facade_roughness`, `facade_wear`, `road_roughness`, `road_wear`, `finish_factor` y `vehicle_weight` no tienen llamadores. `level_at`, `pick_vehicle` y `vehicle_id` solo se usan en pruebas.
- `building_variety_solver.gd` `solve_palette_index()`: sin llamadores.
- `npc_variety_solver.gd` `solve_outfit_index()`: solo lo usa una prueba.
- `physics_bubble.gd` `grid`: nunca se asigna, así que su rama de búsqueda espacial no se ejecuta.

`PropDensitySolver.solve_prop_kind()` **sí está conectado** desde el PR #66, a través de `chunk_district_profile.gd`.

### Pruebas que validan código que el juego no usa

- `witness_call_state.gd`: el sistema de testigos lleva su propio estado y solo reinicia este.
- `ragdoll_settle_guard.gd`: el juego asienta los cuerpos con `ragdoll_rest.gd`.

### Coste por cuadro sin beneficio

- `traffic_fleet.gd`: calcula en cada tick el líder de carril y el nivel LOD de cada coche, y nada los lee.
- `street_economy.gd` `_process()`: `_effects.duplicate()` reserva un array por cuadro aunque no haya efectos.

## 5. Pruebas

Se añaden 16 comprobaciones y el total pasa de 1346 a 1362. Con los scripts anteriores fallan 14.

- `tools/streaming_lifecycle_checks.gd`: cinco vueltas con censo idéntico de nodos, puertas y huérfanos, puertas exteriores que responden, y rehén, chatarra, coche aparcado y coche reanudado ante el director.
- `tools/node_lifecycle_checks.gd`: giro residual del ragdoll, coches congelados, freno de mano, parrilla y control policial, efectos sin autor, bomberos, taller y reaparición al volante.

La comprobación de las vueltas ya pasaba antes: protege frente a regresiones y no corresponde a un fallo corregido. La del ragdoll no puede ejecutarse con el código anterior, y su evidencia es la medición de la sección 2.

Además se estabilizan dos pruebas existentes sin cambiar lo que exigen:

- «La entidad más cercana está en nivel ≤ 1» (`slice9c_checks.gd`) suponía que siempre hay alguien a menos de 80 m del jugador, pero la población es aleatoria. Ahora acerca antes a un peatón.
- «Subir y bajar de un coche civil» (`slice8_locomotion.gd`) trae hasta el jugador el coche más cercano. Si estaba a más de 55 m, la burbuja de física lo tenía congelado y le devolvía su velocidad de crucero al subir: fallaba en 4 de 48 pasadas. Antes no se veía porque el coche elegido era siempre un rival de carrera escapado de la parrilla. Ahora la prueba lo saca de la burbuja antes de colocarlo.
