extends Node
## Rebanada de auditoría: regresiones de fallos encontrados en la revisión de
## código. Cada check falla con el código anterior al arreglo.
## Se ejecuta desde tools/slice2_smoke.gd tras la rebanada 16.
## load() en tiempo de ejecución, no preload(): este script se compila antes de
## que existan los autoloads (GlobalSignals) que usa ese módulo.
const VEHICLE_ACCESS := "res://scripts/vehicle/vehicle_access.gd"
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const VehicleBlastProbe := preload("res://tools/vehicle_blast_probe.gd")
const POLICE_SCENE := "res://scenes/police/police_officer.tscn"
## Fuego de suelo (6 s) + retirada del camión (4 s) y ragdolls (10 y 12 s).
const CLEANUP_WAIT := 13.0
var _tree: SceneTree = null
var _check: Callable = Callable()
var _district: Node = null
var _player: Node3D = null
var _wanted: Node = null
var _signals: Node = null
var _started := false
var _done := false
var _revived_count := 0
func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player") as Node3D
	_wanted = tree.root.get_node_or_null("WantedManager")
	_signals = tree.root.get_node_or_null("GlobalSignals")
func finished() -> bool:
	return _done
func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_wanted.call("clear_wanted")  # estrellas heredadas de la rebanada anterior
	_run()
func _run() -> void:
	print("[A] Auditoría: regresiones")
	_check_dispatcher_queue()
	_check_witness_single_count()
	_check_police_killed_and_retry()
	await _check_vehicle_damaged_once()
	_check_store_rob_e()
	_check_pawn_diner_respawn()
	_check_take_unfreezes()
	_check_traffic_brake_releases()
	await _check_eject_leaves_seat()
	_wanted.call("clear_wanted")  # el robo del 24/7 deja 2 estrellas y la policía mata al jugador en la espera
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
		_check.call(not is_instance_valid(ped) or ped.is_buried(), "un peatón muerto se retira al acabar su ragdoll")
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
				and not bool(car.get("controlled")) and car.has_node("VehicleHealth") \
				and not bool(car.get_node("VehicleHealth").get(&"_exploded")):  # uno ya explotado no emite daño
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
	_check.call(not PhysicsBubble.is_body_frozen(car) and car.collision_mask != 0, "VehicleAccess.take descongela un coche dormido por PhysicsBubble")
	VehicleAccess.release(car)
## El freno por obstáculo se suelta cuando el sensor deja de verlo.
## El rayo se acorta a 1 mm para que el sensor quede libre pase lo que pase delante, y se restaura.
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
	# Sin rumbo no hay parada de cruce: junto a uno, el coche frena con razón.
	var waypoint: Vector3 = car.get("_next_waypoint")
	car.set("_next_waypoint", Vector3.INF)
	# Tampoco un límite heredado de la ruta: el coche va libre hasta 14 m/s.
	var limit: float = car.get("ai_target_speed")
	car.set("ai_target_speed", maxf(14.0, car.linear_velocity.length()))
	car.call("_update_state", 0.0)
	var braking: bool = bool(car.get("_braking"))
	car.set("_next_waypoint", waypoint)
	car.set("ai_target_speed", limit)
	sensor.target_position = reach
	sensor.enabled = was_enabled
	sensor.force_raycast_update()
	_check.call(sensor_free and not braking, "un coche de tráfico suelta el freno cuando el sensor queda libre")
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
	_check.call(not boarding.driving() and _player.global_position.distance_to(seat) > 1.5, "tras la eyección el jugador no vuelve al asiento (%.1f m del coche)" % _player.global_position.distance_to(seat))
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
func _count_revived(_ped) -> void: _revived_count += 1
func _ambulance_for(dispatcher: Node, ped: Node) -> Node:
	for unit in dispatcher.get("_ambulances"):
		if is_instance_valid(unit) and unit.get("_target") == ped:
			return unit
	return null
## Cola del dispatcher: cooldown y flota llena encolan, al liberarse, despacha.
func _check_dispatcher_queue() -> void:
	var dispatcher: Node = _district.get_node_or_null("EmergencyServices")
	var ped_a: Node3D = _spawn(PED_SCENE)
	var ped_b: Node3D = _spawn(PED_SCENE)
	if dispatcher == null or ped_a == null or ped_b == null:
		_check.call(false, "dispatcher y peatones para la cola de ambulancias")
		return
	dispatcher.call("clear_all")
	dispatcher.set("_ambulance_timer", 8.0)
	ped_a.call("knock_down", Vector3.ZERO)
	_check.call(int(dispatcher.call("pending_ambulance_count")) == 1, "pedestrian_down en cooldown de 8 s se encola (no se pierde)")
	dispatcher.call("_process", 8.0)
	_check.call(int(dispatcher.call("pending_ambulance_count")) == 0 and int(dispatcher.call("ambulance_count")) == 1, "al acabar el cooldown se despacha la ambulancia encolada")
	dispatcher.call("dispatch_ambulance", ped_b)
	dispatcher.set("_ambulance_timer", 0.0)
	ped_b.call("knock_down", Vector3.ZERO)
	_check.call(int(dispatcher.call("pending_ambulance_count")) == 1, "con 2 ambulancias activas el caído se encola")
	var amb_a: Node = _ambulance_for(dispatcher, ped_a)
	if amb_a != null: amb_a.free()
	dispatcher.call("_process", 0.0)
	_check.call(int(dispatcher.call("pending_ambulance_count")) == 0,
		"al liberarse una ambulancia se despacha al encolado")
	_revived_count = 0
	_signals.pedestrian_revived.connect(_count_revived)
	var amb_b: Node = _ambulance_for(dispatcher, ped_b)
	var revived: bool = amb_b != null and bool(amb_b.call("revive_now"))
	_signals.pedestrian_revived.disconnect(_count_revived)
	_check.call(revived and _revived_count == 1, "pedestrian_revived se emite una sola vez (dueño: el peatón, %d)" % _revived_count)
	dispatcher.call("clear_all")
	ped_a.queue_free()
	ped_b.queue_free()
## El +25 inmediato y la llamada 911 no se suman dos veces por la misma muerte.
func _check_witness_single_count() -> void:
	var witness: Node = _district.get_node_or_null("WitnessSystem")
	if witness == null or _wanted == null or _signals == null:
		_check.call(false, "testigos, WantedManager y señales para el conteo único")
		return
	_wanted.call("clear_wanted")
	witness.call("cancel")
	witness.set("_cooldown", 0.0)
	_signals.call("emit_civilian_killed", _player)
	witness.call("_process", 3.1)
	var threat: float = float(_wanted.get("threat"))
	_check.call(threat >= 25.0 and threat < 40.0,
		"muerte con llamada 911 no duplica el +25 (threat %.1f)" % threat)
	witness.call("cancel")
	_wanted.call("clear_wanted")
## Matar a un policía por el jugador suma police_killed (+40), los fallos de
## spawn de helicóptero/blindado reintentan con FAILED_SPAWN_RETRY, no por frame.
func _check_police_killed_and_retry() -> void:
	var officer: Node3D = _spawn(POLICE_SCENE)
	if _wanted == null or officer == null:
		_check.call(false, "oficial para probar police_killed")
		return
	_wanted.call("clear_wanted")
	officer.call("take_damage", 99999.0, Vector3.ZERO, true)
	var threat: float = float(_wanted.get("threat"))
	_check.call(is_equal_approx(threat, 40.0),
		"matar a un policía por el jugador suma police_killed +40 (threat %.1f)" % threat)
	var escalation: Node = _district.get_node_or_null("PoliceEscalation")
	if escalation == null:
		_check.call(false, "PoliceEscalation presente para FAILED_SPAWN_RETRY")
		return
	escalation.call("clear_all")
	# Sin jugador en su grupo no hay a quién perseguir y las dos salidas fallan.
	escalation.set("_player", null)  # la referencia cacheada haría salir al helicóptero
	_player.remove_from_group("player")
	escalation.call("_update_helicopter", 5)
	escalation.call("_update_armored", 6)
	_check.call(is_equal_approx(float(escalation.get("_helicopter_timer")), 1.0),
		"fallo de spawn del helicóptero reintenta con FAILED_SPAWN_RETRY")
	_check.call(is_equal_approx(float(escalation.get("_armored_timer")), 1.0),
		"fallo de spawn del blindado reintenta con FAILED_SPAWN_RETRY")
	_player.add_to_group("player")
	escalation.call("clear_all")
	_wanted.call("clear_wanted")
func _check_vehicle_damaged_once() -> void:  # La onda de una explosión emite vehicle_damaged una sola vez (VehicleHealth).
	var count: int = await VehicleBlastProbe.count_emissions(_tree, _district, _signals, _origin())
	_check.call(count == 1, "vehicle_damaged se emite una sola vez en una explosión (%d)" % count)
func _check_store_rob_e() -> void:
	var store: Node = _district.find_child("Store247", true, false)
	var money: Node = _tree.root.get_node_or_null("GlobalMoney")
	if store == null or money == null or _player == null or _wanted == null:
		_check.call(false, "Store247 y GlobalMoney para el robo con la E")
		return
	_wanted.call("clear_wanted")
	_player.global_position = store.call("door_position") + Vector3(0.0, 1.0, 0.0)
	store.call("interact", _player)
	store.set("_rob_cooldown_ends_sec", 0.0)
	var room_pos: Vector3 = (store.call("interior") as Node3D).global_position
	_player.global_position = room_pos + Vector3(2.1, 0.5, -3.9)
	var before := int(money.get("money"))
	var msg := String(store.call("interact", _player))
	_check.call(int(money.get("money")) > before and msg.contains("Caja"), "la E en la caja registradora vacía el 24/7 (%s)" % msg)
	store.call("interact", _player)
	store.call("interact", _player)
	_check.call(int(store.call("rob", _player)) == 0 and float(store.call("rob_cooldown_remaining")) > 0.0, "el cooldown de robo persiste al reentrar a la tienda (T16)")
## La E recoge chatarra en el empeño y, al reaparecer, nadie queda dentro (T17).
func _check_pawn_diner_respawn() -> void:
	var pawn: Node = _district.find_child("PawnShop", true, false)
	var diner: Node = _district.find_child("LibertyDiner", true, false)
	var store: Node = _district.find_child("Store247", true, false)
	var economy: Node = _district.find_child("StreetEconomy", true, false)
	if pawn == null or diner == null or store == null or economy == null or _player == null:
		_check.call(false, "empeño, diner, tienda y carritos presentes")
		return
	_player.set_meta("liberty_scrap", 0)
	_player.global_position = pawn.call("door_position") + Vector3(0.0, 1.0, 0.0)
	pawn.call("interact", _player)
	var room_pos: Vector3 = (pawn.call("interior") as Node3D).global_position
	_player.global_position = room_pos + Vector3(3.3, 0.5, 1.4)
	pawn.call("interact", _player)
	_check.call(int(_player.get_meta("liberty_scrap", 0)) == 1, "la E en la caja de chatarra recoge una pieza (add_scrap)")
	_player.global_position = diner.call("door_position") + Vector3(0.0, 1.0, 0.0)
	diner.call("interact", _player)
	_signals.call("emit_player_respawned")
	_check.call(not bool(store.call("inside")), "al reaparecer, el 24/7 ya no está ocupado (T17)")
	_check.call(not bool(pawn.call("inside")), "al reaparecer, el empeño ya no está ocupado (T17)")
	_check.call(not bool(diner.call("inside")), "al reaparecer, el diner ya no está ocupado (T17)")
	var carts: Array = economy.call("carts")
	if carts.is_empty():
		_check.call(false, "hay carritos para la distancia 3D")
		return
	var cart: Node3D = carts[0]
	_player.global_position = cart.global_position + Vector3(0.0, -200.0, 0.0)
	_check.call(String(cart.call("get_prompt", _player)).is_empty(), "el carrito no vende desde el interior subterráneo (distancia 3D, T17)")
	_player.global_position = cart.global_position + Vector3(0.0, 1.0, 2.0)
