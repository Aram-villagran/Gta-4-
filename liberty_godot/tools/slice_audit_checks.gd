extends Node
## Rebanada de auditoría: regresiones de fallos encontrados en la revisión de
## código. Cada check falla con el código anterior al arreglo.
## Se ejecuta desde tools/slice2_smoke.gd tras la rebanada 16.
## load() en tiempo de ejecución, no preload(): este script se compila antes de
## que existan los autoloads (GlobalSignals) que usa ese módulo.
const VEHICLE_ACCESS := "res://scripts/vehicle/vehicle_access.gd"
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const POLICE_SCENE := "res://scenes/police/police_officer.tscn"
## Fuego de suelo (6 s) + retirada del camión (4 s) y ragdolls (10 y 12 s).
const CLEANUP_WAIT := 13.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _district: Node = null
var _player: Node3D = null
var _started := false
var _done := false

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player") as Node3D

func finished() -> bool:
	return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	print("[A] Auditoría: regresiones")
	_check_take_unfreezes()
	_check_traffic_brake_releases()
	await _check_eject_leaves_seat()
	# Limpiezas con temporizador: se lanzan juntas y se esperan una vez.
	var truck: Node3D = _start_fire_truck()
	var ped: Node3D = _spawn(PED_SCENE)
	var officer: Node3D = _spawn(POLICE_SCENE)
	if ped != null:
		ped.die(Vector3.ZERO, false)
	if officer != null:
		officer.take_damage(99999.0)
		_check.call(not officer.is_in_group("police_officers"),
			"un agente muerto sale del grupo police_officers (no cuenta como policía cerca)")
	# Un objeto liberado se compara igual a null en Godot 4: se anota antes.
	var has_truck: bool = truck != null
	var has_ped: bool = ped != null
	var has_officer: bool = officer != null
	await _tree.create_timer(CLEANUP_WAIT, false).timeout
	if has_truck:
		_check.call(not is_instance_valid(truck),
			"el camión de bomberos se retira tras rociar un fuego de suelo")
	if has_ped:
		_check.call(not is_instance_valid(ped), "un peatón muerto se libera al acabar su ragdoll")
	if has_officer:
		_check.call(not is_instance_valid(officer), "un agente muerto se libera al acabar su ragdoll")
	_done = true

func _origin() -> Vector3:
	return _player.global_position if _player != null else Vector3.ZERO

func _spawn(path: String) -> Node3D:
	var packed: PackedScene = load(path)
	if packed == null:
		_check.call(false, "%s carga" % path)
		return null
	var node := packed.instantiate() as Node3D
	_district.add_child(node)
	node.global_position = _origin() + Vector3(6.0, 1.0, 6.0)
	return node

func _traffic_car(skip: Node = null) -> VehicleBody3D:
	for car: Node in _tree.get_nodes_in_group("traffic"):
		if car != skip and is_instance_valid(car) and car is VehicleBody3D \
				and not bool(car.get("controlled")):
			return car as VehicleBody3D
	return null

## Tomar un coche que PhysicsBubble había congelado lo devuelve a la física.
func _check_take_unfreezes() -> void:
	var car: VehicleBody3D = _traffic_car()
	if car == null:
		_check.call(false, "hay un coche de tráfico para probar VehicleAccess.take")
		return
	var VehicleAccess: GDScript = load(VEHICLE_ACCESS)
	PhysicsBubble._set_kinematic(car, true)
	VehicleAccess.take(car)
	_check.call(not PhysicsBubble.is_body_frozen(car) and car.collision_mask != 0,
		"VehicleAccess.take descongela un coche dormido por PhysicsBubble")
	VehicleAccess.release(car)

## El freno por obstáculo se suelta cuando el sensor deja de verlo.
## El rayo se acorta a 1 mm para que el sensor quede libre pase lo que pase
## delante del coche; después se restaura.
func _check_traffic_brake_releases() -> void:
	var car: VehicleBody3D = _traffic_car()
	var sensor: RayCast3D = car.get("_sensor_center") as RayCast3D if car != null else null
	if sensor == null:
		_check.call(false, "hay un coche de tráfico con sensor para probar el freno")
		return
	var reach: Vector3 = sensor.target_position
	var was_enabled: bool = sensor.enabled
	sensor.target_position = Vector3(0.0, 0.0, -0.001)
	sensor.enabled = true
	sensor.force_raycast_update()
	var sensor_free: bool = not sensor.is_colliding()
	car.set("_panic_timer", 0.0)
	car.set("_state", "drive")
	car.set("_braking", true)
	car.set("_state_timer", 0.0)
	car.call("_update_state", 0.0)
	var braking: bool = bool(car.get("_braking"))
	sensor.target_position = reach
	sensor.enabled = was_enabled
	sensor.force_raycast_update()
	_check.call(sensor_free and not braking,
		"un coche de tráfico suelta el freno cuando el sensor queda libre")

## Tras la eyección, el jugador no vuelve al asiento del coche.
func _check_eject_leaves_seat() -> void:
	var car: VehicleBody3D = _traffic_car()
	var boarding: Node = _player.get_node_or_null(^"VehicleBoarding") if _player != null else null
	if car == null or boarding == null:
		_check.call(false, "hay coche y VehicleBoarding para probar la eyección")
		return
	_player.global_position = car.global_position + Vector3(-2.0, 0.5, 0.0)
	_district.call("_enter_vehicle", car)
	for i: int in 240:
		if boarding.driving():
			break
		await _tree.physics_frame
	if not boarding.driving():
		_check.call(false, "el jugador llega a conducir para probar la eyección")
		return
	_district.call("_on_ejected", -car.global_transform.basis.z, car)
	for i: int in 10:
		await _tree.physics_frame
	var seat: Vector3 = car.global_position
	_check.call(not boarding.driving() and _player.global_position.distance_to(seat) > 1.5,
		"tras la eyección el jugador no vuelve al asiento (%.1f m del coche)"
			% _player.global_position.distance_to(seat))

func _start_fire_truck() -> Node3D:
	var dispatcher: Node = _district.get_node_or_null("EmergencyServices")
	if dispatcher == null:
		_check.call(false, "EmergencyServices presente")
		return null
	var truck: Node3D = dispatcher.dispatch_fire_truck(_origin() + Vector3(12.0, 0.0, 0.0))
	if truck == null:
		print("  (sin plaza para camión de bomberos: se omite el check)")
		return null
	truck.arrive_now()
	return truck
