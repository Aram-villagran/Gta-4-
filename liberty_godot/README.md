# Liberty Godot — Sandbox urbano estilo GTA IV

Sandbox urbano en 3D (Godot 4, GDScript) con distrito procedimental, tráfico civil,
peatones con IA, combate con arsenal, destrucción de vehículos, sistema policial por
estrellas y un club nocturno interior.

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
│   ├── vehicle/
│   │   ├── drivetrain.gd             # Motor y transmisión
│   │   ├── vehicle_motion.gd         # Frenos, Ackermann, motor (compartido)
│   │   └── sedan_controller.gd       # Conducción del jugador
│   ├── traffic/traffic_vehicle.gd    # IA civil, sensores, pánico, reciclado
│   ├── pedestrian/
│   │   ├── pedestrian_ai.gd          # Caminar/huir/morir, dinero
│   │   └── ragdoll_spawner.gd        # Ragdoll físico temporal
│   ├── combat/
│   │   ├── weapon_system.gd          # Pistola, rifle, lanzacohetes
│   │   ├── rocket_projectile.gd      # Proyectil explosivo
│   │   ├── vehicle_health.gd         # Humo → fuego → explosión
│   │   ├── damage_util.gd            # Enrutado de daño (VehicleHealth)
│   │   └── money_pickup.gd           # Recogida de dinero
│   ├── police/
│   │   ├── wanted_manager.gd         # Búsqueda 1-4 estrellas (autoload)
│   │   ├── police_spawner.gd         # Patrullas según estrellas
│   │   ├── police_patrol.gd          # Persecución, PIT, despliegue
│   │   └── police_officer.gd         # Oficial a pie
│   ├── interior/
│   │   ├── nightclub.gd              # Barra, pista, VIP, NPCs
│   │   └── club_music.gd             # Ritmo procedural (sin assets)
│   ├── player/player_controller.gd   # WASD, ratón, salud, chaleco, respawn
│   ├── game/
│   │   ├── game_manager.gd           # Control peatón/vehículo/club
│   │   └── chase_camera.gd           # SpringArm3D + Camera3D
│   ├── ui/hud.gd                     # HUD completo
│   └── world/
│       ├── district_builder.gd       # Asfalto, aceras, edificios, rampas
│       ├── district_props.gd         # Mobiliario físico
│       └── world_spawner.gd          # 10 coches y 24 peatones
└── tools/
    ├── vehicle_bench.gd              # Banco de pruebas del vehículo
    └── slice2_smoke.gd               # Prueba funcional de la Rebanada 2
```

## Controles
| Acción | Tecla / botón |
|--------|---------------|
| Mover (a pie / conduciendo) | WASD |
| Correr (a pie) | Shift |
| Saltar / Freno de mano | Espacio |
| Subir / Bajar del vehículo o entrar en el club | E |
| Apuntar | Clic derecho |
| Disparar | Clic izquierdo |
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

### Prueba funcional de la Rebanada 2
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --headless --path liberty_godot -s res://tools/slice2_smoke.gd
```
Comprueba: tráfico y peatones instanciados, pánico por disparos, daño → fuego → explosión,
ragdoll y dinero al morir, estrellas de búsqueda, patrullas y construcción del club.

### Banco de pruebas del vehículo (headless, 60 Hz fijo)
```bash
"/c/Users/aramv/Downloads/Godot_v4.7.1-stable_win64_console.exe" --headless --path liberty_godot -s res://tools/vehicle_bench.gd
```

Resultados de referencia (binario 4.7.1, fixed-fps 60):
```
reposo: altura=0.765 ruedas_en_contacto=4
aceleracion: 0-50=3.78s 0-100=10.03s maxima=123.8km/h marcha=4 rpm=4414
frenada: desde_50kmh=2.28s distancia=4.91m desaceleracion=6.1m/s2
giro: 2s a 35% gas y volante completo yaw=2.22rad velocidad=24.1km/h
reversa: velocidad=28.9km/h tras_4s=25.31m yaw=0.00rad
```

## Sistemas de juego

- **Tráfico civil**: 10 coches con IA por waypoints, sensores frontales `RayCast3D`
  (mundo, vehículos y peatones), parada en intersecciones, modo pánico al oír disparos
  cercanos y reciclado a 180 m del jugador. Se pueden robar con `E` (delito: 1 estrella).
- **Peatones**: 24 paseantes con animación de caminar/correr, huida en pánico, dinero
  al morir, ragdoll físico de 80 kg autolimpiante, atropello con salida despedida y
  reciclado a 160 m.
- **Combate**: pistola (22 de daño), rifle (18, automático) y lanzacohetes (180 con
  radio de 6 m). Los vehículos tienen 100 de salud: humo a 70, fuego a 35 y explosión
  a los 3 s con onda física de 8 m.
- **Policía**: crímenes suman estrellas (máx. 4); una patrulla por estrella aparece a
  40-80 m, persigue, intenta PIT y despliega dos oficiales a pie que disparan.
- **Club The Triangle**: fachada con neón en la manzana (25, 0), interior a 200 m bajo
  tierra con pista, barra, 8 NPCs bailando, ritmo sintetizado en tiempo real
  (bombo y charles procedurales, sin assets externos) y zona VIP (salud $50,
  chaleco $75, bajar una estrella $200).

## Notas de implementación
- **Física**: 60 ticks/s fijos (`physics_ticks_per_second=60` en project.godot).
- **VehicleBody3D**: `linear_damp_mode = 1` (REPLACE) y `angular_damp_mode = 1` para evitar amortiguación combinada del proyecto.
- **Freno**: Reparto por rueda con bias delantero 62/38, no se usa `brake` del cuerpo (solo afecta a ruedas tractoras).
- **Reversa**: Fuerza dedicada (`REVERSE_FORCE = 3000 N`) con limitador a 8 m/s (≈29 km/h).
- **Dirección**: Ackermann con recorte por velocidad (`STEER_FADE_SPEED = 55 m/s`).
- **Cámara**: SpringArm3D con colisión, interpola posición (18 s⁻¹) y yaw (lerp_angle), pitch fijo -0.12 rad.
- **Jugador**: CharacterBody3D con aceleración exponencial (12 s⁻¹), gravedad de ProjectSettings, respawn a los 4 s.
- **Distrito**: 4×3 manzanas (36 m), calles 14 m, aceras 0.18 m, 3 rampas de salto, props físicos.
- **Iluminación**: WorldEnvironment nocturno, ProceduralSkyMaterial, niebla volumétrica, DirectionalLight3D (luna) con sombras.
- **Capas de colisión**: 1 mundo, 2 vehículos, 4 peatones, 8 dinero.
- **Arquitectura**: todos los scripts por debajo de 300 líneas; lógica compartida en `vehicle_motion.gd`, `damage_util.gd`, `ragdoll_spawner.gd` y `district_props.gd`.

## Créditos
Matemática de conducción, transmisión, neumáticos, cámara y escena urbana portada del
proyecto C++ legacy (LIBERTY) a Godot 4 GDScript. Todo el arte, audio y texto es
original de este proyecto.
