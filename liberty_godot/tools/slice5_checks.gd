extends Node
## Comprobaciones de la Rebanada 5: transmisión, clases de vehículo, arsenal,
## radio, grúa, cobertura, escudo humano, destrucción urbana y zona VIP.
## Se ejecutan desde tools/slice2_smoke.gd.

const SedanScriptPath := "res://scripts/vehicle/drivetrain.gd"
const WorldChecks := preload("res://tools/slice5_world.gd")

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _stage := 0
var _time := 0.0
var _done := false

var _player = null
var _rig = null
var _vehicles: Array = []
var _tow = null
var _target = null
var _test_body: RigidBody3D = null
var _club = null
var _vip = null
var _money_before := 0
var _shield = null
var _shield_ped = null
var _health_before := 0.0
var _lifted := 0

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb

func finished() -> bool:
	return _done

func advance(delta: float) -> void:
	if _done or _check.is_null():
		return
	_time += delta
	match _stage:
		0:
			_stage_drivetrain()
			_stage_camera_and_cover()
			_next()
		1:
			_stage_vehicle_classes()
			_next()
		2:
			if _time >= 0.2:
				_stage_radio_and_tow()
				_next()
		3:
			if _time >= 0.2:
				_stage_tow_result()
				_stage_weapons()
				_next()
		4:
			if _time >= 0.2:
				_stage_gravity_result()
				if _lifted > 0 or _time >= 0.45:  # la consulta a veces aún no ve el cuerpo recién movido
					WorldChecks.run(_tree, _vehicles, _check)
					_next()
		5:
			if _time >= 0.1:
				_check_gravity()
				_next()
		_:
			_advance_club()

func _advance_club() -> void:
	match _stage:
		6:
			_stage_club_setup()
			_next()
		7:
			if _time >= 6.6:
				_stage_vip_result()
				_stage_human_shield()
				_next()
		8:
			if _time >= 0.2:
				_stage_shield_result()
				_cleanup()
				_done = true

func _next() -> void:
	_stage += 1
	_time = 0.0

func _stage_drivetrain() -> void:
	print("[14] Caja de cambios real")
	var drivetrain = load(SedanScriptPath).new()
	var speed := 0.0
	for i in 900:
		drivetrain.update(1.0, speed, 1.0 / 60.0)
		speed += 0.09
	var sequence := ""
	var rpm_drops := true
	for shift in drivetrain.shifts:
		sequence += "%d>%d " % [shift["from"], shift["to"]]
		if float(shift["rpm_after"]) >= float(shift["rpm_before"]):
			rpm_drops = false
	_check.call(sequence.begins_with("1>2 2>3 3>4"),
		"la caja cambia 1ª→2ª→3ª→4ª (%s)" % sequence.strip_edges())
	_check.call(rpm_drops, "las RPM caen al subir de marcha")
	_check.call(drivetrain.torque_multiplier(1) > drivetrain.torque_multiplier(2)
		and drivetrain.torque_multiplier(2) > drivetrain.torque_multiplier(3),
		"el par real baja con cada relación")

func _stage_camera_and_cover() -> void:
	print("[15] Cámaras con V y cobertura")
	_player = _tree.get_first_node_in_group("player")
	_rig = _tree.get_first_node_in_group("camera")
	_check.call(_player != null and _rig != null, "jugador y cámara disponibles")
	if _player == null or _rig == null:
		return
	_rig.set_target(_player, true)
	var names: Array[String] = []
	for i in 3:
		names.append(_rig.cycle_mode())
	_check.call(names.size() == 3 and not ("1ª persona" in names),
		"V recorre las tres cámaras de hombro (%s)" % ", ".join(names))
	_rig.set_target(_player, false)
	_player.toggle_cover()
	_check.call(_player.is_in_cover() and _rig.get("_crouched") == true,
		"la cobertura agacha al jugador y baja la cámara")
	_player.toggle_cover()
	_check.call(not _player.is_in_cover(), "salir de cobertura restaura la altura")

func _stage_vehicle_classes() -> void:
	print("[16] Clases de vehículo, radio y grúa")
	var factory = load("res://scripts/vehicle/traffic_factory.gd")
	for kind in factory.profile_names():
		var vehicle = factory.create(kind)
		# Fuera de la ciudad construida: las clases y la grúa no necesitan suelo.
		vehicle.position = Vector3(700.0 + _vehicles.size() * 8.0, 1.0, 700.0)
		_tree.root.add_child(vehicle)
		vehicle.set_physics_process(false)
		_vehicles.append(vehicle)
	var masses: Array[float] = []
	for vehicle in _vehicles:
		masses.append(vehicle.mass)
	_check.call(_vehicles.size() == 5, "se construyen las cinco clases (%d)" % _vehicles.size())
	_check.call(masses.size() == 5 and masses.max() > masses.min() * 2.5,
		"las masas difieren entre camión y deportivo")
	var wheels_ok := true
	for vehicle in _vehicles:
		var wheels: Array = vehicle.find_children("*", "VehicleWheel3D", true, false)
		if wheels.size() != 4:
			wheels_ok = false
	_check.call(wheels_ok, "cada clase monta cuatro ruedas")
	_tow = _vehicles[_vehicles.size() - 1]
	_target = _vehicles[0]
	_check.call(_tow.get_node_or_null("TowHook") != null, "la grúa lleva gancho magnético")

func _stage_radio_and_tow() -> void:
	var radio = _target.get_node_or_null("VehicleRadio")
	_check.call(radio != null and radio.station_count() >= 3,
		"la radio sintetiza al menos tres emisoras")
	if radio != null:
		radio.set_driving(true)
		var first: String = radio.current_name()
		radio.cycle(1)
		_check.call(radio.current_name() != first, "la rueda cambia de emisora")
		radio.set_driving(false)
	_tow.global_position = Vector3(710.0, 1.2, 710.0)
	_tow.global_rotation = Vector3.ZERO
	_target.global_position = _tow.global_position + Vector3(0.0, 0.0, 4.0)
	_tow.get_node("TowHook").try_hook()

func _stage_tow_result() -> void:
	var hook = _tow.get_node("TowHook")
	_check.call(hook.is_hooked(), "el gancho engancha el auto de detrás")
	if hook.is_hooked():
		hook.release()

func _stage_weapons() -> void:
	print("[17] Arsenal completo y pulso gravitacional")
	var weapons = _player.get_node_or_null("WeaponSystem")
	_check.call(weapons != null and weapons._weapons.size() == 8,
		"el arsenal tiene ocho armas")
	if weapons == null:
		return
	_check.call(weapons._weapons[3]["pellets"] == 8, "la escopeta dispara ocho postas")
	_check.call(weapons._weapons[4].has("zoom"), "el francotirador tiene zoom por rueda")
	_check.call(weapons._weapons[5]["projectile_type"] == "grenade"
		and weapons._weapons[6]["projectile_type"] == "molotov",
		"hay granadas y cócteles Molotov")
	var console = _district.get_node_or_null("CheatConsole")
	_check.call(console != null and console.execute("pulse").contains("Pulso"),
		"F1 desbloquea el Cañón de Pulso")
	_check.call(weapons.is_gravity_unlocked(), "el pulso queda desbloqueado")
	_test_body = RigidBody3D.new()
	_test_body.mass = 300.0
	_test_body.collision_layer = 2
	var shape := SphereShape3D.new()
	shape.radius = 0.6
	var collision := CollisionShape3D.new()
	collision.shape = shape
	_test_body.add_child(collision)
	_tree.root.add_child(_test_body)
	_test_body.global_position = _player.global_position \
		+ (-_player.global_transform.basis.z) * 6.0 + Vector3.UP * 1.0
	_test_body.freeze = false

func _stage_gravity_result() -> void:
	var origin: Vector3 = _player.global_position + Vector3.UP * 1.4
	var direction: Vector3 = -_player.global_transform.basis.z
	var effects = load("res://scripts/combat/weapon_effects.gd")
	_test_body.global_position = origin + direction * 5.4
	_lifted = effects.gravity_pulse(_player, origin, direction, 9.0, _player)

func _check_gravity() -> void:
	_check.call(_lifted > 0 and _test_body.linear_velocity.y > 0.5,
		"el pulso levanta cuerpos rígidos (%d · %.1f m/s)" % [
			_lifted, _test_body.linear_velocity.y])

func _stage_club_setup() -> void:
	print("[19] Club: escenario, pole y cabinas VIP")
	_club = load("res://scenes/interior/nightclub.tscn").instantiate()
	_tree.root.add_child(_club)
	_club.add_child(preload("res://tools/ped_truce.gd").new())  # 25 de salud en la calle: un pandillero lo mataba a mitad del baile
	_club.setup(_player)
	var stage = _club.get_stage()
	_vip = _club.get_vip()
	_check.call(stage != null and stage.spotlight_count() == 3,
		"el escenario monta tres reflectores")
	_check.call(stage != null and stage.dancer_count() == 3,
		"hay bailarinas con coreografía en bucle")
	_check.call(stage != null and stage.get_node_or_null("Pole") != null,
		"la barra de pole dance está presente")
	_check.call(_vip != null and _vip.booth_count() == 3,
		"hay tres cabinas VIP privadas")
	if _vip == null:
		return
	var money = _tree.root.get_node_or_null("GlobalMoney")
	var wanted = _tree.root.get_node_or_null("WantedManager")
	money.add(500)
	wanted.set_stars(2)
	_player.health = 25.0
	_player.armor = 0.0
	_money_before = money.money
	_vip.start_private_dance()
	_check.call(_vip.is_dancing(), "el baile privado de $100 se activa")
	_check.call(money.money == _money_before - 100, "la cabina VIP cobra $100")

func _stage_vip_result() -> void:
	_check.call(not _vip.is_dancing(), "el baile privado termina y cierra cortinas")
	_check.call(_player.health == 100.0 and _player.armor == 100.0,
		"la escena privada restaura salud y chaleco al 100%%")
	var wanted = _tree.root.get_node_or_null("WantedManager")
	wanted.set_stars(2)
	_vip._restore_player()
	_check.call(wanted.stars == 1, "el baile privado baja una estrella")

func _stage_human_shield() -> void:
	print("[20] Escudo humano con G")
	var peds: Array = _tree.get_nodes_in_group("pedestrians")
	for ped in peds:
		if ped.get_state() == "dead":
			continue
		_shield_ped = ped
		break
	if _shield_ped == null:
		_check.call(false, "hay un peatón para usar de escudo")
		return
	_shield_ped.global_position = _player.global_position \
		+ (-_player.global_transform.basis.z) * 1.2
	_shield_ped.velocity = Vector3.ZERO
	_shield = _player.get_node_or_null("HumanShield")
	var grabbed: bool = _shield != null and _shield.grab()
	_check.call(grabbed, "G agarra al peatón como escudo")
	if not grabbed:
		return
	_shield_ped = _shield.held_ped()
	var ped_health: float = _shield_ped._health
	_health_before = _player.health
	_player.armor = 0.0
	_player._dead = false
	_player.take_damage(10.0, Vector3.ZERO, false)
	_check.call(_player.health == _health_before and _shield_ped._health == ped_health - 10.0,
		"el escudo absorbe el daño (jugador %d→%d, peatón %d→%d)" % [
			roundi(_health_before), roundi(_player.health),
			roundi(ped_health), roundi(_shield_ped._health)])

func _stage_shield_result() -> void:
	if _shield != null and _shield.is_holding():
		_shield.release(true)
	_check.call(_player.shield == null, "soltar el escudo libera al peatón")

func _cleanup() -> void:
	if _club != null and is_instance_valid(_club):
		_club.free()
	if _test_body != null and is_instance_valid(_test_body):
		_test_body.free()
	for vehicle in _vehicles:
		if is_instance_valid(vehicle):
			vehicle.free()
