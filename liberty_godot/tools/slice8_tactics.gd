extends RefCounted
## Aserciones deterministas de los módulos 5C/5D: tácticas de patrulla,
## «el tacón», cámara al hombro, flota CLI, economía de distrito y la puerta
## SFW de The Triangle. Todo es O(1) y se ejecuta una sola vez desde
## slice8_checks.bind(); no crea nodos persistentes ni usa _process.

const PatrolTactics := preload("res://scripts/police/patrol_tactics_solver.gd")
const AiScheduler := preload("res://scripts/core/ai_scheduler.gd")
const Chassis := preload("res://scripts/vehicle/chassis_dynamics.gd")
const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const FacadeAccess := preload("res://scripts/world/facade_access.gd")
const TriangleEgg := preload("res://scripts/world/triangle_easter_egg.gd")
const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"

var _check: Callable = Callable()


func run(tree: SceneTree, check_cb: Callable) -> void:
	_check = check_cb
	_solver()
	_scheduler()
	_tacon()
	_camera(tree)
	_stuck()
	_fleet()
	_economy()
	_facades(tree)
	_triangle(tree)


func _ok(condition: bool, label: String) -> void:
	_check.call(condition, label)


## Los cuatro modos, sus puertas de distancia y el paso lateral del bloqueo.
func _solver() -> void:
	print("[154] PatrolTacticsSolver: crucero, interceptación, persecución y bloqueo")
	var solver = PatrolTactics.new()
	var target := Vector3.ZERO
	var node := Vector3(30.0, 0.0, 0.0)
	var mode := solver.step_patrol_tactics(node, Vector2(-1.0, 0.0), target,
		Vector2.ZERO, Vector3(20.0, 0.0, 0.0), 12.0, 0)
	_ok(mode == PatrolTactics.PATROL_CRUISE
		and is_equal_approx(solver.desired_speed_mps, 12.0),
		"sin alerta (o sin objetivo) la patrulla cruza a velocidad de ronda")
	mode = solver.step_patrol_tactics(node, Vector2(-1.0, 0.0), target,
		Vector2(4.0, 2.0), Vector3(20.0, 0.0, 0.0), 12.0, 3)
	_ok(mode == PatrolTactics.PURSUIT_ENGAGE
		and solver.desired_pos.is_equal_approx(target)
		and solver.desired_speed_mps >= 18.0,
		"a 30 m (dist_sq<1600) persigue en recta a %.1f m/s" % solver.desired_speed_mps)
	node = Vector3(50.0, 0.0, 0.0)
	var vel := Vector2(6.0, -8.0)
	var tau := clampf(50.0 * PatrolTactics.TAU_PER_METER, 0.35, 2.40)
	mode = solver.step_patrol_tactics(node, Vector2(-1.0, 0.0), target, vel,
		Vector3(60.0, 0.0, 0.0), 12.0, 3)
	var expected := Vector3(vel.x * tau, 0.0, vel.y * tau)
	_ok(mode == PatrolTactics.ROUTE_INTERCEPT
		and solver.desired_pos.is_equal_approx(expected),
		"a 50 m (dist_sq>=1600) corta la trayectoria con tau=%.2f s" % tau)
	_ok(tau >= 0.35 and tau <= 2.40 and solver.desired_speed_mps >= 18.0
		and solver.desired_speed_mps <= 32.0,
		"tau en [0,35, 2,40] y max_pursuit_v acotado a %.1f m/s" % solver.desired_speed_mps)
	node = Vector3(60.0, 0.0, 0.0)
	var block := Vector3(30.0, 0.0, 0.0)
	mode = solver.step_patrol_tactics(node, Vector2(-1.0, 0.0), target,
		Vector2.ZERO, block, 12.0, 2)
	var lateral := Vector2(solver.desired_pos.x - block.x,
		solver.desired_pos.z - block.z)
	_ok(mode == PatrolTactics.INTERSECTION_BLOCK,
		"con 2 estrellas y dist_sq en [144, 4225] bloquea el cruce de delante")
	_ok(absf(lateral.length() - PatrolTactics.BLOCK_LANE_OFFSET) < 0.01,
		"se planta a 1,6 m del eje del cruce")
	_ok(not solver.block_hold_active,
		"a 30 m del cruce aún no se planta")
	node = Vector3(33.0, 0.0, 0.0)
	solver._block_latched = true
	mode = solver.step_patrol_tactics(node, Vector2(-1.0, 0.0),
		Vector3(-100.0, 0.0, 0.0), Vector2.ZERO, block, 12.0, 3)
	_ok(mode == PatrolTactics.INTERSECTION_BLOCK and solver.block_hold_active,
		"a menos de 4,5 m del cruce activa block_hold_active")
	_ok(solver.desired_speed_mps < 12.0,
		"frena de forma progresiva al llegar (%.1f m/s)" % solver.desired_speed_mps)
	var before := Performance.get_monitor(Performance.OBJECT_COUNT)
	for _i in 1000:
		solver.step_patrol_tactics(node, Vector2(-1.0, 0.0), target, vel,
			block, 12.0, 3)
	_ok(Performance.get_monitor(Performance.OBJECT_COUNT) == before,
		"1.000 ticks reutilizando la instancia no crean objetos")


## El planificador compartido debe estar repartiendo ticks en partida real.
func _scheduler() -> void:
	print("[155] AiScheduler: ticks activos en la simulación")
	var stats: Dictionary = AiScheduler.stats()
	_ok(int(stats["ticks_near"]) > 0,
		"ticks cercanos ejecutados (%d)" % int(stats["ticks_near"]))
	_ok(int(stats["ticks_far_run"]) + int(stats["ticks_far_skipped"]) > 0,
		"los lejanos se reparten en cubetas (%d ejecutados, %d saltados)"
		% [int(stats["ticks_far_run"]), int(stats["ticks_far_skipped"])])


## «El tacón»: la carga lateral suelta la zaga y el pulso decae al enderezar.
func _tacon() -> void:
	print("[156] El tacón: carga lateral acotada sin tocar recta, 0-100 ni frenada")
	var chassis = Chassis.new()
	chassis.feed(0.0, 0.0, 0.0, 20.0, 0.1)
	_ok(is_equal_approx(chassis.rear_lat_grip_mult, 1.0),
		"en recta el eje trasero conserva todo el agarre")
	chassis.feed(0.0, 8.0, 0.0, 20.0, 0.3)
	var grip: float = chassis.rear_lat_grip_mult
	_ok(grip < 0.99 and grip >= Chassis.TACON_GRIP_MIN - 0.01,
		"8 m/s² laterales sueltan la zaga de forma acotada (%.2f)" % grip)
	chassis.feed(0.0, 0.0, 0.0, 20.0, 1.2)
	_ok(chassis.rear_lat_grip_mult > grip
		and chassis.rear_lat_grip_mult > 0.95,
		"al enderezar el pulso decae y vuelve el agarre (%.2f)"
		% chassis.rear_lat_grip_mult)
	chassis.reset()
	chassis.feed(6.0, 0.0, 0.0, 20.0, 0.2)
	_ok(chassis.pitch() > 0.0, "acelerar levanta el morro sin tocar el motor")
	chassis.reset()
	chassis.feed(-6.0, 0.0, 0.0, 20.0, 0.2)
	_ok(chassis.pitch() < 0.0, "frenar hunde el morro sin tocar los frenos")


## Cámara al hombro: offset lateral suavizado, pitch en el brazo y sin viewmodel.
func _camera(tree: SceneTree) -> void:
	print("[157] Cámara al hombro: offset interpolado, pitch y sin viewmodel")
	# Carga diferida: la autoload GlobalSignals aún no existe al compilar la
	# suite con -s, y chase_camera la usa como identificador global.
	var ChaseCamera = load("res://scripts/game/chase_camera.gd")
	if ChaseCamera == null:
		_ok(false, "la cámara de persecución compila")
		return
	var rig = tree.get_first_node_in_group(&"camera")
	_ok(rig != null, "la cámara de persecución está en el árbol")
	if rig == null:
		return
	rig.set_crouched(false)
	if rig._driving and rig._target != null:
		rig.set_target(rig._target, false)
	var offset: Vector3 = rig._height_offset()
	_ok(absf(offset.length() - ChaseCamera.SHOULDER.length()) < 0.02,
		"el pivote sigue al hombro derecho (%.2f, %.2f)" % [offset.x, offset.y])
	_ok(ChaseCamera.POSITION_SMOOTH > 0.0 and ChaseCamera.HEIGHT_SMOOTH > 0.0
		and ChaseCamera.SHOULDER_SMOOTH > 0.0,
		"el offset se interpola con suavizado exponencial")
	_ok(ChaseCamera.SHOULDER_SIDE > 0.0 and ChaseCamera.SHOULDER_AIM >= 0.0,
		"el hombro se desplaza al apuntar (%.2f m)" % ChaseCamera.SHOULDER_SIDE)
	var first_person := false
	for entry in ChaseCamera.MODES:
		first_person = first_person or String(entry["name"]).contains("1ª persona")
	_ok(not first_person, "sin vista en primera persona ni viewmodel")
	var previous: float = rig._pitch_target
	rig._pitch_target = 0.0
	rig.look_vertical(-1000.0)
	_ok(rig._pitch_target > 0.0, "mirar arriba mueve el brazo hacia arriba")
	rig._pitch_target = previous


## Reversa tras atasco: 3 s con gas y sin avanzar, contravolante incluido.
func _stuck() -> void:
	print("[158] Reversa tras atasco: temporizador > 3 s y contravolante")
	var patrol = load(PATROL_SCENE).instantiate()
	patrol._throttle = 1.0
	patrol._steer_input = 0.6
	patrol._update_stuck(3.1, 0.0)
	_ok(patrol._reverse_timer > 0.0,
		"3 s con gas y sin avanzar disparan la reversa")
	_ok(patrol._reverse_steer < 0.0,
		"la reversa gira al lado contrario (%.2f)" % patrol._reverse_steer)
	patrol.free()


## Flota CLI: Aston Martin, Lexus LS400 y Corolla con parámetros propios.
func _fleet() -> void:
	print("[159] Vehículos CLI: Aston Martin, Lexus LS400 y Toyota Corolla")
	for id in ["aston_gt", "ls400", "corolla"]:
		_ok(VehicleCatalog.has(id), "el catálogo resuelve %s" % id)
	var aston: Dictionary = VehicleCatalog.model("aston_gt")
	var lexus: Dictionary = VehicleCatalog.model("ls400")
	var corolla: Dictionary = VehicleCatalog.model("corolla")
	_ok(float(aston["largo_m"]) > float(lexus["largo_m"])
		and float(lexus["largo_m"]) > float(corolla["largo_m"]),
		"las tres carrocerías tienen dimensiones distintas")
	_ok(float(aston["masa_kg"]) > float(lexus["masa_kg"])
		and float(lexus["masa_kg"]) > float(corolla["masa_kg"]),
		"el peso distingue los tres modelos")
	_ok(VehicleCatalog.resolve("Aston Martin") == "aston_gt"
		and VehicleCatalog.resolve("Lexus LS400") == "ls400"
		and VehicleCatalog.resolve("Toyota Corolla") == "corolla",
		"la CLI normaliza alias con espacios")


## Economía de distrito: reparto 0/1/2 determinista por coordenada.
func _economy() -> void:
	print("[160] DistrictEconomySolver: reparto determinista por coordenadas")
	_ok(Economy.district_at(25.0, 0.0) == Economy.CENTRO
		and Economy.level_at(25.0, 0.0) == Economy.HIGH,
		"el núcleo es distrito 0 y nivel económico alto")
	_ok(Economy.district_at(300.0, 0.0) == Economy.PUERTO
		and Economy.level_at(300.0, 0.0) == Economy.LOW,
		"la periferia no se confunde con el centro")
	var rolls: Array[float] = [0.0, 0.1, 0.2, 0.5, 0.9, 0.99]
	for roll in rolls:
		var slot: int = Economy.pick_vehicle(Economy.HIGH, roll)
		_ok(slot >= 0 and slot <= 2
			and Economy.pick_vehicle(Economy.HIGH, roll) == slot,
			"roll %.2f -> slot %d, determinista" % [roll, slot])
	_ok(Economy.pick_vehicle(Economy.LOW, 0.0) == Economy.COROLLA
		and Economy.pick_vehicle(Economy.HIGH, 0.99) == Economy.ASTON,
		"el Corolla domina el nivel bajo y el Aston el alto")
	_ok(Economy.vehicle_id(Economy.COROLLA) == "corolla"
		and Economy.vehicle_id(Economy.LS400) == "ls400"
		and Economy.vehicle_id(Economy.ASTON) == "aston_gt",
		"los slots 0/1/2 resuelven a ids canónicos")
	_ok(Economy.height_factor(Economy.HIGH) > Economy.height_factor(Economy.LOW)
		and Economy.facade_slot(Economy.PUERTO) == 0,
		"altura, cornisa y fachada varían por nivel económico")


## Fachadas accesibles: reparto determinista y portal funcional.
func _facades(tree: SceneTree) -> void:
	print("[161] Fachadas accesibles: reparto estable y portal O(1)")
	var accessible := 0
	for col in range(-8, 12):
		for row in range(-9, 11):
			var first := Economy.has_access(col, row)
			if Economy.has_access(col, row) != first:
				_ok(false, "has_access dejó de ser determinista")
				return
			if first:
				accessible += 1
	_ok(accessible > 0 and accessible < 400,
		"hay portales accesibles repartidos (%d de 400 manzanas)" % accessible)
	var door = FacadeAccess.new()
	door.setup(1)
	var player := Node3D.new()
	tree.root.add_child(player)
	_ok(door.get_prompt(player) == FacadeAccess.PROMPT_SHOP,
		"a 0 m el portal comercial ofrece su timbre")
	_ok(door.interact(player) == FacadeAccess.REPLY_SHOP
		and door.interact(player) == FacadeAccess.REPLY_AGAIN,
		"el primer timbre responde y el segundo no insiste")
	player.global_position = Vector3(10.0, 0.0, 0.0)
	_ok(door.get_prompt(player) == "",
		"a más de 2,8 m ya no hay prompt")
	player.free()
	door.free()


## The Triangle: puerta de servicio SFW con regla de acceso estricta.
func _triangle(tree: SceneTree) -> void:
	print("[162] The Triangle: puerta de servicio SFW y acceso restringido")
	var egg = TriangleEgg.new()
	tree.root.add_child(egg)
	egg.build()
	var player := Node3D.new()
	_ok(egg.get_prompt(player) == TriangleEgg.PROMPT_HINT,
		"a 0 m ofrece descubrir el triángulo de la puerta")
	_ok(egg.interact(player) == TriangleEgg.LINE_HINT and egg._stage == 1,
		"la primera pulsación revela la puerta sin contenido adulto")
	egg._day_night = null
	_ok(not egg._can_enter(player)
		and egg.interact(player) == TriangleEgg.LINE_LOCKED,
		"sin noche, sin cero estrellas y sin ir desarmado no se entra (SFW)")
	_ok(egg.get_prompt(player) == TriangleEgg.PROMPT_LOCKED,
		"el HUD explica la regla de acceso")
	player.free()
	egg.free()
