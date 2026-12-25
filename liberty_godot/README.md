# Liberty Godot — Sandbox urbano estilo GTA IV

Sandbox urbano en 3D (Godot 4, GDScript) con distrito procedimental, tráfico civil,
peatones con IA, combate con arsenal, destrucción de vehículos, sistema policial por
estrellas, club nocturno interior, audio procedural, taller de reparación, tiempo bala
y consola de trucos.

## Requisitos
- Godot 4.7.1 (binario console probado: `Godot_v4.7.1-stable_win64_console.exe`)

## Estructura
```
liberty_godot/
├── project.godot
├── scenes/
│   ├── world/district_01.tscn        # Distrito jugable (~12 manzanas)
│   ├── vehicle/sedan.tscn            # Sedán 1400 kg, tracción trasera
│   ├── traffic/traffic_sedan.tscn    # Coche civil con sensores y VehicleHealth
│   ├── pedestrian/pedestrian.tscn    # Peatón CharacterBody3D con animaciones
│   ├── combat/rocket_projectile.tscn # Cohete con explosión de área
│   ├── combat/money_pickup.tscn      # Dinero recogible
│   ├── police/police_patrol.tscn     # Patrulla con sirenas y salud
│   ├── police/police_officer.tscn    # Oficial a pie
│   ├── interior/nightclub.tscn       # Club The Triangle
│   ├── player/player.tscn            # Peatón jugador (salud, chaleco, armas)
│   └── ui/hud.tscn                   # HUD: velocidad, salud, dinero, estrellas, arma
├── scripts/
│   ├── global_signals.gd             # Autoload de señales globales
│   ├── global_money.gd               # Autoload de dinero
│   ├── audio/
│   │   ├── sfx_synth.gd              # Síntesis procedural de efectos (WAV)
│   │   └── sfx_manager.gd            # Autoload: pool 3D, motor, sirena, chirrido
│   ├── visual/
│   │   ├── character_visual.gd       # Cuerpos compuestos y animación de extremidades
│   │   ├── vehicle_lights.gd         # Faros, pilotos, reversa y torreta policial
│   │   ├── vehicle_fx.gd             # Montaje de luces y chispas de choque
│   │   ├── vehicle_paint.gd          # Repintado por instancia
│   │   └── impact_fx.gd              # Impactos de bala, chispas y marcas de derrape
│   ├── vehicle/
│   │   ├── drivetrain.gd             # Motor y transmisión
│   │   ├── vehicle_motion.gd         # Frenos, Ackermann, motor (compartido)
│   │   ├── sedan_controller.gd       # Conducción del jugador
│   │   └── theft_reaction.gd         # Reacción del dueño al robo: pánico o pelea
│   ├── traffic/traffic_vehicle.gd    # IA civil, sensores, pánico, reciclado
│   ├── pedestrian/
│   │   ├── pedestrian_ai.gd          # Caminar/huir/morir, dinero
│   │   ├── pedestrian_roles.gd       # Arquetipos: civil, curioso, pandillero
│   │   ├── witness_system.gd         # Testigos que llaman al 911
│   │   └── ragdoll_spawner.gd        # Ragdoll físico temporal
│   ├── combat/
│   │   ├── weapon_system.gd          # Pistola, rifle, lanzacohetes
│   │   ├── melee_combat.gd           # Puños: combo de tres golpes y esquive
│   │   ├── rocket_projectile.gd      # Proyectil explosivo
│   │   ├── vehicle_health.gd         # Humo → fuego → explosión → chatarra
│   │   ├── damage_util.gd            # Enrutado de daño (VehicleHealth)
│   │   └── money_pickup.gd           # Recogida de dinero
│   ├── police/
│   │   ├── wanted_manager.gd         # Búsqueda 0-6 estrellas (autoload)
│   │   ├── police_spawner.gd         # Patrullas según estrellas
│   │   ├── police_patrol.gd          # Persecución, PIT, despliegue
│   │   ├── police_officer.gd         # Oficial a pie
│   │   ├── police_escalation.gd      # Escalada 3-6 estrellas
│   │   ├── roadblock.gd              # Puesto: 2 patrullas, 2 oficiales, clavos
│   │   ├── police_dog.gd             # Perro K-9 que persigue y muerde
│   │   ├── police_helicopter.gd      # Helicóptero 5★: foco, estrobos, ráfagas
│   │   └── armored_truck.gd          # Blindado 6★: embiste y lanza cohetes
│   ├── emergency/
│   │   ├── dispatcher.gd             # Central: despacha ambulancias y bomberos
│   │   ├── ambulance.gd              # Ambulancia con paramédicos que reaniman
│   │   └── fire_truck.gd             # Camión con chorro que apaga y empuja
│   ├── interior/
│   │   ├── nightclub.gd              # Barra, pista, VIP, NPCs
│   │   └── club_music.gd             # Ritmo procedural (sin assets)
│   ├── player/player_controller.gd   # WASD, ratón, salud, chaleco, muerte
│   ├── player/parkour.gd             # Trepar muros, deslizarse y subir escaleras
│   ├── shops/gun_store.gd            # Armería clandestina con seis puestos
│   ├── modes/mayhem_mode.gd          # Frenesí: lanzacohetes y munición infinita
│   ├── core/records_manager.gd       # Autoload: récords persistentes en JSON
│   ├── game/
│   │   ├── game_manager.gd           # Control peatón/vehículo/club/taller
│   │   ├── bullet_time.gd            # Autoload: tiempo bala con carga
│   │   └── chase_camera.gd           # SpringArm3D + Camera3D
│   ├── ui/
│   │   ├── hud.gd                    # HUD completo (incluye barra de tiempo bala)
│   │   └── cheat_console.gd          # Consola F1: vehículos, munición, clima, frenesí, récords
│   └── world/
│       ├── district_builder.gd       # Asfalto, aceras, edificios, rampas
│       ├── district_props.gd         # Mobiliario físico
│       ├── pay_n_spray.gd            # Taller: reparación y repintado (tarifa del barrio)
│       ├── harbor_water.gd           # Puerto: flotación 4 s, hundimiento y natación
│       ├── elevated_train.gd         # Tren elevado cada 45 s con tejados transitables
│       ├── tunnel_reverb.gd          # Túnel ámbar con eco en el bus Master
│       ├── safehouse.gd              # Piso franco: garaje, salud, 6 h y estrellas
│       ├── street_economy.gd         # Perritos calientes y cajeros destructibles
│       ├── street_race.gd            # Carrera nocturna de neón a 2 vueltas
│       ├── weather_system.gd         # Tormentas, lluvia y asfalto resbaladizo
│       ├── interact_hub.gd           # Selección del comercio más cercano con E
│       ├── slice7_bootstrap.gd       # Monta todos los módulos de la Rebanada 7
│       └── world_spawner.gd          # 10 coches y 24 peatones
└── tools/
    ├── vehicle_bench.gd              # Banco de pruebas del vehículo
    ├── slice2_smoke.gd               # Prueba funcional de las Rebanadas 2 a 7
    ├── slice6_checks.gd              # Comprobaciones de la Rebanada 6
    └── slice7_checks.gd              # Comprobaciones de la Rebanada 7
```

## Controles
| Acción | Tecla / botón |
|--------|---------------|
| Mover (a pie / conduciendo) | WASD |
| Correr (a pie) | Shift |
| Nitro (conduciendo y acelerando) | Shift |
| Saltar / Freno de mano | Espacio |
| Esquive lateral (solo con los puños activos) | Espacio |
| Tiempo bala | Q o botón central del ratón |
| Consola de trucos | F1 o ~ |
| Subir / bajar del vehículo, entrar en el club o usar un comercio | E |
| Apuntar | Clic derecho |
| Disparar | Clic izquierdo |
| Combo de puñetazos (solo con los puños activos) | Clic izquierdo |
| Alternar puños / arma | X |
| Pistola / Rifle / Lanzacohetes | 1 / 2 / 3 |
| Recargar | R |
| Mirar (ratón) | Movimiento del ratón |
| Liberar cursor | Esc |

## Ejecutar

### Jugar (ventana)
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --path liberty_godot
```
O abre `liberty_godot/project.godot` en el editor de Godot y pulsa **F5**.

### Verificación headless (arranque sin errores)
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --headless --path liberty_godot --quit-after 300
```

### Prueba funcional (todas las rebanadas)
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --headless --path liberty_godot -s res://tools/slice2_smoke.gd
```
Comprueba: tráfico y peatones instanciados, pánico por disparos, daño → fuego → explosión
con chatarra persistente, ragdoll y dinero al morir, estrellas de búsqueda, patrullas,
construcción del club, el taller Pay 'n' Spray (cobro, reparación y estrellas), el tiempo
bala, la consola de trucos y la muerte del jugador con ragdoll, letrero ELIMINADO,
bloqueo de armas y reaparición en el hospital. La Rebanada 6 añade la escalada de 3 a 6
estrellas (puestos de control, K-9, helicóptero y blindado), las ambulancias y los camiones
de bomberos, los arquetipos de peatón, los testigos del 911, el combate a puños y la
reacción del dueño al robo. La Rebanada 7 añade el puerto con agua física, el tren
elevado, el túnel con reverb, la armería, el piso franco, los carritos y cajeros, la
carrera nocturna, las tormentas, el parkour, el modo frenesí y los récords persistidos
en `user://liberty_records.json` (comando `records` en F1).

Tras el distrito base, `slice2_smoke.gd` encadena las rebanadas registradas en
`tools/slice_registry.gd` (de la 4 a la 16, en ese orden). Las rebanadas nuevas se
registran solo ahí. El resumen final es `RESULTADO: N comprobaciones, todas correctas.`
y el proceso sale con código 0, o 1 si algo falla.

### Herramientas sueltas (no forman parte de la prueba funcional)
| Script | Uso |
|---|---|
| `tools/vehicle_bench.gd` | Banco del vehículo, headless (abajo). |
| `tools/script_probe.gd` | Compila scripts con los autoloads cargados: `-s res://tools/script_probe.gd -- res://ruta.gd ...` |
| `tools/perf_bench.gd`, `tools/perf_probe.gd`, `tools/stream_probe.gd` | Rendimiento de IA, ciudad y streaming. En headless no hay render: las cifras de dibujo solo valen en ventana. |
| `tools/capture_city.gd`, `tools/capture_views.gd` | Capturas de aspecto. Solo en ventana; guardan en `user://shots`. |
| `tools/adult_preview.gd` | Vista previa interactiva en ventana; se cierra con Esc. |

### Banco de pruebas del vehículo (headless, 60 Hz fijo)
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --headless --path liberty_godot -s res://tools/vehicle_bench.gd
```

Resultados de referencia (binario 4.7.1, fixed-fps 60; medidos el 2026-12-14 sobre `8d08888`).
El banco imprime además sus propios criterios (`OK`/`FALLO`): son ellos, no estas cifras, los que deciden.
```
reposo: altura=0.821 ruedas_en_contacto=4
aceleracion: 0-50=3.53s 0-100=9.67s maxima=125.4km/h marcha=4 rpm=4473
caja: cambios=3 down=0 secuencia=1>2 2>3 3>4 par_por_marcha=11.32, 7.23, 5.03, 3.77
frenada 50→0: tiempo=1.15s distancia=8.24m picada=4.0° up=1.00
frenada 100→0: tiempo=2.32s distancia=33.36m picada=3.8° up=1.00
giro: 2s a 35% gas y volante completo yaw=2.30rad velocidad=33.2km/h
balanceo: max=3.4° up=1.00 velocidad=40.4km/h
reversa: velocidad=-27.8km/h tras_4s=22.57m yaw=0.00rad
patrulla 50→0: tiempo=1.13s distancia=8.19m up_min=1.00
```

## Sistemas de juego

- **Tráfico civil**: 10 coches con IA por waypoints, sensores frontales `RayCast3D`
  (mundo, vehículos y peatones), parada en intersecciones, modo pánico al oír disparos
  cercanos y reciclado a 180 m del jugador. Se pueden robar con `E` (delito: 1 estrella).
  Fuera del núcleo, 16 semáforos acompañan al jugador y regulan los cruces a menos de
  100 m, con onda verde hacia el este y el sur.
- **Peatones**: 24 paseantes con animación de caminar/correr, huida en pánico, dinero
  al morir, ragdoll físico de 80 kg autolimpiante, atropello con salida despedida y
  reciclado a 160 m.
- **Arquetipos de peatón**: cada peatón sortea un papel: 65 % civil, 20 % curioso que
  graba el suceso con el teléfono iluminado durante 5 s y 15 % pandillero que, si se
  siente provocado a menos de 10 m, saca el arma y dispara. Un civil provocado también
  puede bajar a pelear a puñetazos.
- **Testigos y robo**: un testigo a menos de 25 m (y sin policía a 60 m) llama al 911 y
  muestra un icono «911» durante 4 s; al completar la llamada sube una estrella.
  Intimidarlo o derribarlo corta la llamada. Al robar un coche civil, el dueño sortea su
  reacción: 45 % no hace nada, 30 % arranca en pánico 2,5 s y 25 % baja a pelear como
  camorrista hostil; el robo nunca se impide.
- **Combate**: pistola (22 de daño), rifle (18, automático) y lanzacohetes (180 con
  radio de 6 m). Los vehículos tienen 100 de salud: humo a 70, fuego a 35 y explosión
  a los 3 s con onda física de 8 m. El coche calcinado no desaparece: queda de chatarra
  negra, con humo, motor y faros apagados, al menos 20 s antes de reciclarse fuera de
  cámara.
- **Combate cuerpo a cuerpo**: `X` alterna entre puños y arma; con los puños activos el
  clic izquierdo encadena un combo de tres golpes (9, 10 y 14 de daño, ventana de 1,1 s
  y 0,35 s de enfriamiento) que empuja y eleva al objetivo, y Espacio hace un esquive
  lateral de 9 m/s con 0,8 s de recarga (hacia la izquierda; con `D` hacia la derecha).
  Mientras tanto se bloquean el salto y el disparo.
- **Muerte y hospital**: a 0 de salud (a pie o al explotar el coche que conduce) el
  jugador es expulsado, su malla se oculta y aparece un ragdoll de 80 kg impulsado por
  la explosión; el juego pasa a cámara lenta 2,5 s con el letrero rojo **ELIMINADO**
  mientras `is_player_dead` bloquea disparo, movimiento, armas y entrada a vehículos.
  A los 3 s reaparece vivo en un punto seguro, con 100 % de salud, 0 estrellas y $100
  de gastos médicos.
- **Códigos de Despacho**: el jugador ve el nivel de búsqueda como «CÓDIGO 1-6» junto al
  minimapa, CONFIRMADO si la policía le ve o BÚSQUEDA si no; «estrellas» es el nombre
  interno del mismo nivel. Conducir sin que le vean un coche que la policía no le conoce
  baja la amenaza 18 puntos, una vez por avistamiento.
- **Policía**: crímenes suman estrellas (0-6); hasta una patrulla por estrella (máx. 4)
  aparece a 40-80 m, persigue, intenta PIT y despliega dos oficiales a pie que disparan.
- **Escalada policial**: con 3 estrellas aparecen puestos de control 70 m por delante
  (máx. 2, cada 10 s) con dos patrullas cruzadas, dos oficiales y una tira de clavos que
  cruza la calle. Con 5 estrellas entra un helicóptero que vuela a 26 m, barre el suelo
  con un `SpotLight3D` de 45 m, alterna estrobos rojos y azules y dispara ráfagas de
  7 de daño cada 2,5 s con línea de visión hasta 60 m. Con 6, un blindado de 9 t embiste
  a 22 m/s y lanza cohetes explosivos (90 de daño y 6 m de radio) cada 4 s hasta 45 m.
  Los perros K-9 (máx. 2) salen desde 3 estrellas solo si el interruptor K-9 está
  activo: corren a 9 m/s y muerden 14 de daño cada 1,6 s.
- **Emergencias**: la central escucha las señales de peatón derribado, vehículo en
  llamas y vehículo destruido. Despacha ambulancias (máx. 2, una cada 8 s) que llegan
  junto al herido, despliegan dos paramédicos y lo reaniman en 2 s; y camiones de
  bomberos (máx. 2, uno cada 10 s) que rocían cada 0,3 s una esfera de 4 m que apaga el
  incendio y empuja a peatones y cuerpos. Las dos unidades aparecen a 30-45 m del suceso
  y se retiran al terminar.
- **Club The Triangle**: fachada con neón en la manzana (25, 0), interior a 200 m bajo
  tierra con pista, 8 NPCs bailando, 3 bailarinas con pole y reflectores, barra de
  bebidas ($50, cura 40) y ritmo sintetizado en tiempo real (bombo y charles
  procedurales, sin assets externos). Tres cabinas VIP con cortinas y neón: el baile
  privado cuesta $100, usa una cámara dedicada, restaura salud y chaleco al 100 % y
  baja una estrella.
- **Audio procedural**: todos los efectos se sintetizan al arrancar (WAV mono 22 050 Hz,
  sin ficheros): disparos por arma, explosiones, motor con pitch por RPM, chirrido de
  neumáticos según derrape, sirenas en 3D sobre la patrulla más cercana y monedas.
- **Atmósfera visual**: humanoides compuestos con extremidades articuladas y ropa por
  rol, faros y pilotos funcionales, torretas rojas/azules, chispas en choques,
  impactos de bala con polvo y marcas de derrape que se desvanecen.
- **Taller Pay 'n' Spray**: garaje con cartel luminoso en la manzana (-32, 10). Aparcar
  un vehículo dañado durante 2 s cuesta $188 en el centro, repara al 100 %, lo repinta de un color
  aleatorio y quita hasta 3 estrellas.
- **Vehículos**: sedán, SUV, deportivo, camión ligero y grúa con masa,
  suspensión y motor propios; caja automática 1ª→4ª visible en el HUD, radio con
  `N` o la rueda del ratón, luces de freno, reversa y direccionales, humo de cofre
  que crece con el daño, cuatro cámaras con `V`, control aéreo `W/S/A/D`, puertas y
  cofre desprendibles, llantas que revientan con disparos o clavos, eyección por
  parabrisas en impactos frontales a más de 90 km/h y drive-by con pistola,
  rifle o escopeta.
- **Arsenal y destrucción**: escopeta recortada (8 postas con impulso fuerte),
  francotirador con zoom por rueda, granadas y Molotov con fuego persistente,
  Cañón de Pulso Gravitacional desde `F1`, headshots letales, cobertura con `C`
  o `Ctrl`, escudo humano con `G`, hidrantes en surtidor, semáforos que caen,
  ventanales rompibles y clavos en la calzada.
- **Tiempo bala, nitro y trucos**: `Q` ralentiza el mundo a 0,35 con filtro desaturado
  y barra de carga en el HUD; `Shift` al acelerar da nitro con llamas azules; `F1`
  abre una consola para invocar coches y patrullas, rellenar munición, cambiar el código,
  alternar gravedad baja y activar o desactivar las unidades K-9 con `k9` (o la casilla
  «Unidades K-9 activas»). La Rebanada 7 suma `weather` (tormenta), `mayhem` (frenesí)
  y `records` (récords de la sesión).
- **Puerto y agua**: dársena al este de la avenida x=100. Los coches que caen al agua
  flotan 4 s y luego se hunden; el jugador nada hasta las escaleras del muelle, que lo
  devuelven a tierra.
- **Tren elevado**: dos estaciones y un tren cada 45 s sobre la vía z=-25, a 12,2 m de
  altura; los tejados de los vagones se pueden pisar y usar como transporte.
- **Túnel**: paso subterráneo ámbar bajo la avenida x=0 con `AudioEffectReverb` en el bus
  Master, de modo que motor y disparos suenan con eco al cruzar.
- **Comercios y servicios**: la armería clandestina vende munición, chaleco, granadas,
  Molotovs, escopeta recortada y francotirador desde su mostrador `E`; el piso franco
  guarda el vehículo en el garaje, cura al 100 %, adelanta 6 h el ciclo y borra las
  estrellas; los carritos dan un perrito por $13 en el centro (+25 % salud) y los cajeros ATM
  revientan con disparos o explosiones y sueltan billetes a cambio de 2 estrellas.
- **Identidad por barrio**: cada barrio tiene su mezcla de cinco arquetipos de coche, que
  derrapan distinto y se nombran al subirse. Los precios dependen del barrio del local
  (`mx_district_economy.gd`). El deshuesadero de Industrial, en (-85, 258), compra coches
  de la calle: entra conduciendo y pulsa `E`. Paga menos si están dañados o te buscan.
- **Carrera nocturna**: en la salida de (0, 25) se apuesta $100 contra tres deportivos
  de neón; dos vueltas de 300 m y el ganador cobra $200.
- **Clima y parkour**: tormentas periódicas o forzadas con `weather`: lluvia, asfalto
  brillante, 25 % menos de agarre y peatones que se cubren. El parkour permite trepar
  fachadas, deslizarse sobre el cofre de un coche en movimiento y subir por las
  escaleras de incendio hasta las azoteas.
- **Frenesí y récords**: el icono flotante de la avenida z=75 arranca 90 s de
  lanzacohetes y munición infinita ($150 y 3 puntos por coche destruido). Los récords
  (tiempo con 5-6 estrellas, coches destruidos, salto más largo y dinero máximo) se
  guardan en `user://liberty_records.json` y se consultan con `records`.

## Notas de implementación
- **Física**: 60 ticks/s fijos (`physics_ticks_per_second=60` en project.godot).
- **VehicleBody3D**: `linear_damp_mode = 1` (REPLACE) y `angular_damp_mode = 1` para evitar amortiguación combinada del proyecto.
- **Freno**: Reparto por rueda con bias delantero 62/38, no se usa `brake` del cuerpo (solo afecta a ruedas tractoras).
- **Reversa**: Fuerza dedicada (`REVERSE_FORCE = 2000 N`) con limitador a 4 m/s (≈14 km/h).
- **Dirección**: Ackermann con recorte por velocidad (`STEER_FADE_SPEED = 55 m/s`).
- **Cámara**: SpringArm3D con colisión, interpola posición (18 s⁻¹) y yaw (lerp_angle), pitch fijo -0.12 rad.
- **Jugador**: CharacterBody3D con aceleración exponencial (12 s⁻¹), gravedad de ProjectSettings, muerte con ragdoll de 80 kg y respawn a los 3 s en un punto seguro.
- **Distrito**: 4×3 manzanas (36 m), calles 14 m, aceras 0.18 m, 3 rampas de salto, props físicos.
- **Iluminación**: WorldEnvironment nocturno, ProceduralSkyMaterial, niebla volumétrica, DirectionalLight3D (luna) con sombras.
- **Capas de colisión**: 1 mundo y vehículos (capa por defecto), 4 peatones, 8 dinero.
- **Audio**: `AudioStreamWAV` generado con `PackedByteArray` (16 bits mono, 22 050 Hz);
  los bucles usan `LOOP_FORWARD`. En headless (driver `Dummy`) no se crean reproductores.
- **Tiempo bala**: `Engine.time_scale = 0.35`; la carga se descuenta en tiempo real
  dividiendo el delta entre la escala y la desaturación se aplica al `Environment`.
- **Arquitectura**: todos los scripts de 300 líneas como máximo; lógica compartida en
  `vehicle_motion.gd`, `damage_util.gd`, `ragdoll_spawner.gd`, `district_props.gd`,
  `vehicle_fx.gd` e `impact_fx.gd`.

## Créditos
Matemática de conducción, transmisión, neumáticos, cámara y escena urbana portada del
proyecto C++ legacy (LIBERTY) a Godot 4 GDScript. Todo el arte, audio y texto es
original de este proyecto.
