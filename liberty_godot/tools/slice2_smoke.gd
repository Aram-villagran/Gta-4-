extends SceneTree
## Prueba funcional headless de la Rebanada 2.
## Ejecuta el distrito y verifica tráfico, peatones, combate, policía y club.
## Uso: godot --headless --path liberty_godot -s res://tools/slice2_smoke.gd

const DamageUtil := preload("res://scripts/combat/damage_util.gd")

var _district: Node = null
var _signals: Node = null
var _money: Node = null
var _wanted: Node = null

var _checks := 0
var _fails: Array[String] = []
var _stage := 0
var _stage_time := 0.0

var _vehicle = null
var _ped = null
var _money_before := 0


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/world/district_01.tscn")
	_district = packed.instantiate()
	root.add_child(_district)


func _process(delta: float) -> bool:
	if _signals == null:
		_bind_autoloads()
		if _signals == null:
			return false

	_stage_time += delta
	match _stage:
		0:
			if _stage_time >= 0.3:
				_stage_initial_world()
				_next_stage()
		1:
			if _stage_time >= 0.2:
				_stage_shots_and_panic()
				_next_stage()
		2:
			if _stage_time >= 0.2:
				_stage_damage_vehicle()
				_next_stage()
		3:
			if _stage_time >= 0.2:
				_stage_burning()
				_next_stage()
		4:
			if _stage_time >= 8.0 or (_vehicle != null and not is_instance_valid(_vehicle)):
				_stage_vehicle_exploded()
				_next_stage()
		5:
			if _stage_time >= 0.2:
				_stage_kill_pedestrian()
				_next_stage()
		6:
			if _stage_time >= 0.2:
				_stage_money_and_wanted()
				_next_stage()
		7:
			if _stage_time >= 8.0:
				_stage_police()
				_next_stage()
		8:
			_stage_club()
			_finish()
			return true
	return false


func _bind_autoloads() -> void:
	_signals = root.get_node_or_null("GlobalSignals")
	_money = root.get_node_or_null("GlobalMoney")
	_wanted = root.get_node_or_null("WantedManager")


func _next_stage() -> void:
	_stage += 1
	_stage_time = 0.0


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  OK   ", label)
	else:
		_fails.append(label)
		print("  FALLO ", label)


func _stage_initial_world() -> void:
	print("[1] Mundo poblado")
	var traffic: Array = get_nodes_in_group("traffic")
	var peds: Array = get_nodes_in_group("pedestrians")
	var player = get_first_node_in_group("player")
	_check(traffic.size() >= 8, "tráfico instanciado (%d)" % traffic.size())
	_check(peds.size() >= 20, "peatones instanciados (%d)" % peds.size())
	_check(player != null, "jugador presente y en el grupo player")
	if not traffic.is_empty():
		_vehicle = traffic[0]
	if not peds.is_empty():
		_ped = peds[0]


func _stage_shots_and_panic() -> void:
	print("[2] Disparos provocan pánico en el tráfico")
	if _vehicle == null:
		_check(false, "hay un vehículo civil para probar")
		return
	_signals.emit_shot(_vehicle.global_position, 0)
	_check(_vehicle._panic_timer > 0.0, "el vehículo cercano entra en pánico")


func _stage_damage_vehicle() -> void:
	print("[3] Daño progresivo al vehículo")
	if _vehicle == null:
		_check(false, "hay un vehículo para dañar")
		return
	var health = _vehicle.get_node_or_null("VehicleHealth")
	_check(health != null, "el vehículo expone VehicleHealth")
	if health == null:
		return
	DamageUtil.apply(_vehicle, 70.0, Vector3.ZERO, true)
	_check(health.health <= 40.0, "la salud del vehículo baja tras impactos (%.0f)" % health.health)


func _stage_burning() -> void:
	print("[4] El vehículo arde y prepara la explosión")
	if _vehicle == null or not is_instance_valid(_vehicle):
		return
	var health = _vehicle.get_node_or_null("VehicleHealth")
	if health == null:
		_check(false, "el vehículo conserva su VehicleHealth")
		return
	_check(health._burning, "el motor arde y arranca la cuenta atrás")


func _stage_vehicle_exploded() -> void:
	print("[5] El vehículo explota")
	# Un nodo liberado en Godot 4 compara igual a null, así que ambos casos cuentan.
	_check(_vehicle == null or not is_instance_valid(_vehicle),
		"el vehículo destruido sale de la escena")


func _stage_kill_pedestrian() -> void:
	print("[6] Peatón abatido con ragdoll y dinero")
	if _ped == null or not is_instance_valid(_ped):
		var alive: Array = get_nodes_in_group("pedestrians")
		_ped = alive[0] if not alive.is_empty() else null
	if _ped == null:
		_check(false, "hay un peatón vivo")
		return
	_money_before = _money.money
	DamageUtil.apply(_ped, 100.0, Vector3(4, 2, 0), true)
	_check(_ped.get_state() == "dead", "el peatón muere al recibir el impacto")
	_check(_ped._collision_shape.disabled, "el cuerpo deja de colisionar (ragdoll activo)")


func _stage_money_and_wanted() -> void:
	print("[7] Dinero recogible y nivel de búsqueda")
	var pickups: Array = get_nodes_in_group("money_pickups")
	_check(pickups.size() > 0, "el peatón suelta dinero ($) al morir")
	if pickups.size() > 0:
		pickups[0]._on_body_entered(get_first_node_in_group("player"))
	_check(_money.money > _money_before, "el dinero recogido sube el saldo")
	_check(_wanted.stars >= 1, "matar a un civil sube las estrellas (%d)" % _wanted.stars)


func _stage_police() -> void:
	print("[8] Respuesta policial")
	var patrols: Array = get_nodes_in_group("police")
	_check(patrols.size() >= 1, "aparecen patrullas con búsqueda activa (%d)" % patrols.size())


func _stage_club() -> void:
	print("[9] Club nocturno The Triangle")
	var club_scene: PackedScene = load("res://scenes/interior/nightclub.tscn")
	_check(club_scene != null, "la escena del club carga")
	if club_scene == null:
		return
	var club = club_scene.instantiate()
	root.add_child(club)
	var player = get_first_node_in_group("player")
	club.setup(player)
	_check(club.get_node_or_null("BarCounter") != null, "el club construye la barra")
	_check(club.get_node_or_null("VIPPlatform") != null, "el club construye la zona VIP")
	_check(club.has_method("interact"), "el club expone interacción de barra/VIP")


func _finish() -> void:
	print("")
	if _fails.is_empty():
		print("RESULTADO: %d comprobaciones, todas correctas." % _checks)
		quit(0)
	else:
		print("RESULTADO: %d comprobaciones, %d fallos." % [_checks, _fails.size()])
		for f in _fails:
			print("  - ", f)
		quit(1)
