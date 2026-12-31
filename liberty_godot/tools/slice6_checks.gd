extends Node
## Rebanada 6: escalada 3-6 con K-9, helicóptero y blindado, emergencias,
## arquetipos, testigos del 911, cuerpo a cuerpo y reacciones al robo.
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const OPEN_GROUND := Vector3(700.0, 1.0, 700.0)  # fuera de la ciudad construida
var _tree: SceneTree = null
var _traffic := TrafficFreeze.new()
var _check: Callable = Callable()
var _signals: Node = null
var _wanted: Node = null
var _player = null
var _escalation = null
var _dispatcher = null
var _witness = null
var _spawner = null
var _steps: Array = []
var _step := 0
var _wait := 0.0
var _rocket = null
var _ped = null
var _burn_car = null
var _car_health = null
var _punch_ped = null
var _punch_health := 0.0
var _stars := 0
var _cars: Array = []
var _brawler = null
var _gang = null  # pandillero hostil de _roles_stage: con la física apagada sobrevive al test si no se libera
func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_player = tree.get_first_node_in_group("player")
	_escalation = district.get_node_or_null("PoliceEscalation")
	_dispatcher = district.get_node_or_null("EmergencyServices")
	_witness = district.get_node_or_null("WitnessSystem")
	_spawner = district.get_node_or_null("PoliceSpawner")
	_steps = [
		[_escalation_stage, 0.15], [_dog_stage, 0.35], [_heli_stage, 0.05],
		[_heli_fire_stage, 0.3], [_rocket_stage, 0.4], [_emergency_stage, 0.2],
		[_roles_stage, 0.05], [_roles_fire_stage, 0.15],
		[_witness_stage, 0.15], [_melee_stage, 0.2], [_cleanup, 0.05]]
func finished() -> bool:
	return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0
func advance(delta: float) -> void:
	if _check.is_null(): return
	_wait -= delta
	if _wait > 0.0: return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		(step[0] as Callable).call()
		_wait = step[1]
		if _wait > 0.0: return
func _escalation_stage() -> void:
	print("[24] Escalada: 3 a 6 estrellas, K-9, helicóptero y blindado")
	_check.call(_escalation != null and _dispatcher != null and _witness != null,
		"el distrito monta escalada, emergencias y testigos")
	if _spawner != null: _spawner.set_process(false)
	_clear_police()
	if _witness != null: _witness.cancel()
	# Cruce despejado: el puesto, los perros y los disparos caen en calzada.
	_traffic.freeze(_tree)  # un coche encima del jugador tapa los rayos del helicóptero y del pandillero
	_player.global_position = Vector3(0.0, 0.95, -25.0)
	_player.rotation = Vector3.ZERO
	_escalation.clear_all()  # reinicia los intentos fallidos: el puesto sale ya
	_signals.k9_enabled = false
	_wanted.set_stars(3)
	_escalation.update_escalation(0.0)
	var blocks: Array = _tree.get_nodes_in_group("roadblocks")
	_check.call(not blocks.is_empty(), "la policía corta la avenida (%d)" % blocks.size())
	if not blocks.is_empty():
		var block = blocks[0]
		block.finish_now()
		_check.call(block.cruiser_count() == 2 and block.officer_count() == 2 \
			and block.has_spike_strip(), "dos patrullas, dos oficiales, tira de clavos")
	_escalation.clear_all()
	_signals.k9_enabled = true
	_wanted.set_stars(3)
	_escalation.update_escalation(0.0)
func _dog_stage() -> void:
	var dogs: Array = _tree.get_nodes_in_group("police_dogs")
	_check.call(not dogs.is_empty(), "el interruptor K-9 despliega perros (%d)" % dogs.size())
	if not dogs.is_empty():
		var dog = dogs[0]
		dog.global_position = _player.global_position \
			- _player.global_transform.basis.z * 1.2
		var health: float = _player.health
		_check.call(dog.bite(), "el K-9 muerde al jugador al alcanzarlo")
		_check.call(_player.health < health,
			"la mordida resta salud (%.0f→%.0f)" % [health, _player.health])
	_escalation.clear_all()
	_wanted.set_stars(5)
	_escalation.update_escalation(0.0)
func _heli_stage() -> void:
	var heli = _escalation.helicopter()
	_check.call(heli != null, "con 5 estrellas aparece el helicóptero")
	if heli == null: return
	_check.call(heli.has_searchlight(), "el reflector SpotLight3D barre el suelo")
	_check.call(is_equal_approx(heli.target_altitude(), 26.0), "el helicóptero vuela a 26 m sobre el jugador")
	heli.set_physics_process(false)  # fija la posición: su propia IA la movería al reanudarse hacia su altura de vuelo
	heli.global_position = _player.global_position + Vector3.UP * 8.0
func _heli_fire_stage() -> void:
	var heli = _escalation.helicopter()
	if heli == null: return
	_traffic.freeze(_tree)
	var health: float = _player.health
	_check.call(heli.fire_burst(), "la ráfaga aérea alcanza al jugador")
	_check.call(_player.health < health,
		"la ráfaga resta salud (%.0f→%.0f)" % [health, _player.health])
	_wanted.set_stars(6)
	_escalation.update_escalation(0.0)
	var armored = _escalation.armored()
	_check.call(armored != null, "con 6 estrellas entra el blindado")
	if armored == null: return
	_check.call(armored.mass_kg() >= 8000.0,
		"el blindado pesa 9 t y embiste sin frenar (%.0f kg)" % armored.mass_kg())
	_rocket = armored.fire_rocket()
	_check.call(_rocket != null, "el blindado dispara un proyectil explosivo")
func _rocket_stage() -> void:
	if _rocket == null or not is_instance_valid(_rocket):
		_check.call(false, "el proyectil del blindado vuela hacia el jugador")
	else:
		var speed: float = _rocket.linear_velocity.length()
		_check.call(speed >= 30.0, "el cohete sale a %.0f m/s" % speed)
		_rocket.free()
	_rocket = null
	_escalation.clear_all()
	_wanted.set_stars(0)
	_signals.k9_enabled = false
	_ped = _first_ped()
	_check.call(_ped != null, "hay un peatón para atropellar")
	if _ped != null:
		_ped.knock_down(Vector3(2.0, 1.0, 0.0))
		_check.call(_ped.is_downed(), "el peatón queda inconsciente en el suelo")
	_burn_car = load(FACTORY_PATH).create("sedan")
	_tree.root.add_child(_burn_car)
	_burn_car.global_position = OPEN_GROUND
	_car_health = _burn_car.get_node_or_null("VehicleHealth")
	_cars.append(_burn_car)
	_car_health.take_damage(80.0, Vector3.ZERO, false)
func _emergency_stage() -> void:
	if _ped != null and is_instance_valid(_ped):
		var amb = _unit_for("ambulances", _ped)
		if amb == null and _dispatcher != null:
			amb = _dispatcher.dispatch_ambulance(_ped)
		_check.call(amb != null, "la ambulancia acude con sirena")
		if amb != null:
			amb.arrive_now()
			_check.call(amb.revive_now(), "los paramédicos reaniman al peatón")
			_check.call(_ped.get_state() != "downed", "el peatón vuelve a caminar")
	_check.call(_car_health != null and _car_health.is_burning(), "el vehículo arde antes de que lleguen los bomberos")
	var truck = _unit_for("fire_trucks", _burn_car)
	if truck == null and _dispatcher != null:
		_dispatcher.clear_all()  # otro incendio pudo ocupar la flota
		truck = _dispatcher.dispatch_fire_truck(_burn_car)
	_check.call(truck != null, "el camión de bomberos acude al incendio")
	if truck == null: return
	# Boquilla a menos de un metro del coche para medir el chorro con certeza.
	truck.global_position = _burn_car.global_position + Vector3(0.0, 0.0, 3.0)
	truck.rotation = Vector3.ZERO
	var pushed: int = truck.spray_once()
	_check.call(pushed >= 1, "el chorro empuja a los cuerpos del entorno (%d)" % pushed)
	_check.call(not _car_health.is_burning(), "el agua sofoca el incendio")
func _roles_stage() -> void:
	var ped = _first_ped()
	_check.call(ped != null, "hay un peatón para el arquetipo")
	if ped == null: return
	var roles = ped.get_node_or_null("Roles")
	print("TRZ ", ped, ped.get_path(), ped.get_children())
	_check.call(roles != null, "el peatón trae su nodo de arquetipo")
	if roles == null: return
	roles.set_role("gawker")
	roles.start_gawking(_player.global_position)
	_check.call(roles.phone_visible(), "el curioso graba con la luz del teléfono")
	roles.set_role("gang")
	roles.become_hostile()
	_check.call(roles.is_hostile() and roles.is_armed(), "el pandillero saca el arma al sentirse provocado")
	ped.set_physics_process(false)  # fija la posición: su propia IA de patrulla la movería al reanudarse
	_gang = ped
	ped.global_position = _player.global_position + _player.global_transform.basis.x * 2.0
func _roles_fire_stage() -> void:
	var ped = _first_ped()
	if ped == null: return
	var roles = ped.get_node_or_null("Roles")
	if roles == null: return
	_traffic.freeze(_tree)
	var health: float = _player.health
	var fired: bool = roles.attack_once()
	if not fired:  # un coche o peatón de paso tapó el rayo: se prueba desde el otro lado
		ped.global_position = _player.global_position - _player.global_transform.basis.x * 2.0
		fired = roles.attack_once()
	_check.call(fired, "el pandillero dispara al jugador")
	_check.call(_player.health < health,
		"el disparo resta salud (%.0f→%.0f)" % [health, _player.health])
	# Un testigo cercano llama al 911, no queda policía que lo impida.
	var caller = _first_ped()
	if caller == null:
		_check.call(false, "hay un testigo disponible para el 911")
		return
	caller.global_position = _player.global_position + Vector3(-3.0, 0.0, 0.0)
	caller.set_physics_process(false)
	_witness.cancel()
	_witness._cooldown = 0.0
	_clear_police()
	_check.call(_witness.report_crime(_player.global_position, caller) != null,
		"un testigo llama al 911")
	_check.call(_witness.icon() != null and _witness.icon().name == "Call911",
		"el icono 911 flota sobre el testigo")
	_stars = _wanted.stars
func _witness_stage() -> void:
	_traffic.thaw()
	print("TRZ2 ", _witness._caller, _witness._loads, _witness._call_timer, " ", _wanted.threat)
	_witness._process(4.1)
	print("TRZ3 ", _witness._caller, " ", _wanted.threat)
	_check.call(_wanted.stars == _stars + 1, "la llamada completada sube una estrella (%d→%d)" % [_stars, _wanted.stars])
	_check.call(not _witness.is_calling() and _witness.icon() == null,
		"el icono desaparece al terminar la llamada")
	# Intimidar al testigo cancela la llamada sin sumar estrellas.
	_witness._cooldown = 0.0
	_stars = _wanted.stars
	var caller = _first_ped()
	if caller != null: _clear_police()
	if caller != null: _witness.report_crime(_player.global_position, caller)
	if caller != null: caller.set_physics_process(false)
	_check.call(caller != null and _witness.intimidate(caller), "intimidar al testigo corta la llamada")
	_check.call(not _witness.is_calling() and _witness.icon() == null,
		"la llamada intimidada no deja icono")
	_check.call(_wanted.stars == _stars, "la llamada cancelada no sube estrellas")
	var melee = _player.get_node_or_null("MeleeCombat")
	_check.call(melee != null, "el jugador lleva el combate cuerpo a cuerpo")
	if melee == null: return
	melee.toggle_fists()
	_check.call(melee.is_fists() and _signals.melee_mode, "X cambia el arma por los puños")
	_punch_ped = _first_ped()
	if _punch_ped != null:
		_punch_ped.global_position = _player.global_position \
			- _player.global_transform.basis.z * 1.6
		_punch_health = _punch_ped._health
func _melee_stage() -> void:
	var melee = _player.get_node_or_null("MeleeCombat")
	if melee == null: return
	var hits: int = melee.punch()
	_check.call(hits >= 1, "el combo conecta con el peatón de enfrente (%d)" % hits)
	_check.call(_punch_ped != null and _punch_ped._health < _punch_health,
		"el puñetazo resta salud al peatón")
	_check.call(melee.dodge(), "Espacio hace el esquive lateral")
	# El primer golpe abre combo 0, el segundo, sin enfriamiento, encadena el 1.
	melee._punch_cd = 0.0
	_check.call(melee.punch() >= 1 and melee.combo_index() == 1, "el segundo golpe encadena el combo")
	melee.toggle_fists()
	_check.call(not melee.is_fists() and not _signals.melee_mode,
		"al desactivar los puños vuelve el arma")
	for kind in ["panic", "fight"]:
		var car = load(FACTORY_PATH).create("sedan")
		_tree.root.add_child(car)
		car.global_position = OPEN_GROUND + Vector3(20.0 if kind == "panic" else 30.0, 0.0, 0.0)
		_cars.append(car)
		var theft = car.get_node_or_null("TheftReaction")
		_check.call(theft != null, "el vehículo civil monta la reacción al robo")
		if theft == null: continue
		theft.set_reaction(kind)
		if kind == "panic":
			_check.call(theft.intercept(_player) and theft.is_panicking(),
				"el conductor arranca en pánico al robo")
			continue
		_check.call(theft.intercept(_player) and theft.brawler_spawned(),
			"otro conductor baja a pelear a golpes")
		_brawler = theft.brawler()
		_check.call(_brawler != null and _brawler.is_in_group("brawlers"),
			"el dueño sale como camorrista a pie")
		var roles = _brawler.get_node_or_null("Roles") if _brawler != null else null
		_check.call(roles != null and roles.is_hostile(),
			"el camorrista queda enardecido contra el jugador")
func _unit_for(group_name: String, target) -> Node:
	for node in _tree.get_nodes_in_group(group_name):
		if is_instance_valid(node) and node.get("_target") == target:
			return node
	return null
func _first_ped() -> Node:
	for ped in _tree.get_nodes_in_group("pedestrians"):
		if not is_instance_valid(ped): continue
		if ped.has_method("is_downed") and ped.is_downed(): continue
		if ped.get_state() == "dead" or not ped.visible: continue
		return ped
	# La reserva puede tener a todos lejos: uno propio al lado del jugador.
	var own: Node3D = load("res://scenes/pedestrian/pedestrian.tscn").instantiate()
	_player.get_parent().add_child(own)
	own.global_position = _player.global_position + Vector3(3.0, 0.0, 0.0)
	return own
func _clear_police() -> void:
	for node in _tree.get_nodes_in_group("police") + _tree.get_nodes_in_group("police_officers"): node.queue_free()
func _cleanup() -> void:
	_escalation.clear_all()
	_dispatcher.clear_all()
	_witness.cancel()
	_signals.k9_enabled = false
	_signals.melee_mode = false
	_wanted.set_stars(0)
	if _spawner != null: _spawner.set_process(true)
	for node in _cars + [_brawler, _gang]:
		if node != null and is_instance_valid(node):
			node.free()
	_gang = null
	Engine.time_scale = 1.0
