extends Node
## Comprobaciones extra de la Rebanada 5: capa de colisión de los vehículos,
## drive-by, eyección frontal, piezas desprendibles, fuego del Molotov y
## barra de bebidas del club. Se ejecutan desde tools/slice2_smoke.gd.

## Zona de pruebas fuera de la ciudad construida: sin manzanas, muros ni tráfico.
## Los vehículos de estas comprobaciones no necesitan suelo.
const OPEN_GROUND := Vector3(700.0, 1.0, 700.0)

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _stage := 0
var _time := 0.0
var _done := false

var _player = null
var _vehicle = null
var _extras = null
var _fire = null
var _burn_ped = null
var _ped_health := 0.0
## Mínimo visto mientras arde: una ambulancia puede revivirlo y devolverle la
## salud completa antes de que llegue la comprobación.
var _ped_min := INF
var _lifted := 0
var _car_y := 0.0
var _club = null
var _bar_money := 0
var _death_car = null
var _barrel = null
var _death_money := 0
var _signals: Node = null
var _wanted: Node = null

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_wanted = tree.root.get_node_or_null("WantedManager")

func finished() -> bool:
	return _done

func advance(delta: float) -> void:
	if _done or _check.is_null():
		return
	_time += delta
	_track_burning()
	if _stage < 4:
		_advance_setup()
	else:
		_advance_death()

## El fuego retiene al peatón de prueba y se anota su salud mínima.
func _track_burning() -> void:
	if _burn_ped != null and is_instance_valid(_burn_ped):
		_ped_min = minf(_ped_min, float(_burn_ped._health))
		if _fire != null and is_instance_valid(_fire):  # SimDirector le reactiva la física al cambiar de nivel
			_burn_ped.set_physics_process(false)
			_burn_ped.global_position = _fire.global_position

func _advance_setup() -> void:
	match _stage:
		0:
			_stage_vehicle()
			_next()
		1:
			if _time >= 0.15:
				_stage_place_car()
				_stage_fire()
				_stage_bar()
				_next()
		2:
			if _time >= 0.15:
				_stage_pulse()
				_next()
		3:
			# El fuego quema cada FIRE_TICK (0,4 s): con 1,0 s caen dos ticks y la
			# comprobación no depende de que el primero llegue justo a tiempo.
			if _time >= 1.0:
				_stage_results()
				_stage_death_setup()
				_next()

func _advance_death() -> void:
	match _stage:
		4:
			if _time >= 0.15:
				_stage_detonate()
				_next()
		5:
			if _is_death_wreck() or _time >= 6.0:
				_next()
		6:
			if _time >= 0.15:
				_stage_death_checks()
				_next()
		7:
			if not _signals.is_player_dead or _time >= 20.0:
				_stage_respawn_checks()
				_cleanup()
				_done = true

func _next() -> void:
	_stage += 1
	_time = 0.0

func _stage_vehicle() -> void:
	print("[21] Vehículos en capa 2, drive-by y eyección")
	_player = _tree.get_first_node_in_group("player")
	var factory = load("res://scripts/vehicle/traffic_factory.gd")
	_vehicle = factory.create("sedan")
	_tree.root.add_child(_vehicle)
	_vehicle.set_physics_process(false)
	_vehicle.global_position = OPEN_GROUND
	_check.call((_vehicle.collision_layer & 2) != 0,
		"los vehículos ocupan la capa 2 (capa=%d)" % _vehicle.collision_layer)
	_extras = _vehicle.get_node_or_null("VehicleExtras")
	_check.call(_extras != null, "el vehículo monta los extras")
	if _extras != null:
		_extras._part_cooldown = 0.0
		_extras._on_crash(20.0)
		_check.call(_extras.detached_parts() > 0,
			"un choque fuerte arranca una pieza (%d)" % _extras.detached_parts())
		_check_ejection()
	_check_drive_by()

func _check_ejection() -> void:
	_extras.set_driver(_player)
	_extras._overspeed_time = 4.0
	_extras._prev_velocity = -_vehicle.global_transform.basis.z * 30.0
	_extras._prev_speed = 30.0
	_extras._on_crash(20.0)
	_check.call(_extras._ejected,
		"el impacto frontal a más de 90 km/h eyecta al conductor")
	_extras.clear_driver()

func _check_drive_by() -> void:
	var weapons = _player.get_node_or_null("WeaponSystem")
	if weapons == null:
		_check.call(false, "el jugador lleva el sistema de armas")
		return
	_check.call(bool(weapons._weapons[0].get("drive_by")),
		"la pistola lleva la marca drive_by")
	_vehicle.add_to_group("player_vehicle")
	weapons._current_weapon = 0
	weapons._holstered = false  # empuña la pistola
	weapons._fire_timer = 0.0
	var before: int = weapons._weapons[0]["ammo_current"]
	weapons._try_fire()
	_vehicle.remove_from_group("player_vehicle")
	_check.call(weapons._weapons[0]["ammo_current"] == before - 1,
		"drive-by: la pistola dispara desde el vehículo")

func _stage_place_car() -> void:
	print("[22] Pulso sobre un auto real, fuego y barra")
	_vehicle.freeze = false
	# Aislado en el vacío: nada del entorno amortigua el impulso del pulso.
	_vehicle.global_position = Vector3(OPEN_GROUND.x, 30.0, OPEN_GROUND.z)
	_vehicle.linear_velocity = Vector3.ZERO
	_vehicle.angular_velocity = Vector3.ZERO

## El pulso se lanza un fotograma después de colocar el auto para que su
## cuerpo físico ya esté en el espacio y la onda lo alcance.
func _stage_pulse() -> void:
	var effects = load("res://scripts/combat/weapon_effects.gd")
	_car_y = _vehicle.global_position.y
	# Hacia arriba y centrado en el coche: el empuje vertical es inequívoco.
	var origin: Vector3 = _vehicle.global_position - Vector3.UP * 5.4
	_lifted = effects.gravity_pulse(_player, origin, Vector3.UP, 9.0, _player)

func _stage_fire() -> void:
	var peds: Array = _tree.get_nodes_in_group("pedestrians")
	for ped in peds:
		if ped.get_state() != "dead":
			_burn_ped = ped
			break
	if _burn_ped == null:
		return
	_burn_ped.set_physics_process(false)
	_burn_ped.global_position = _player.global_position + Vector3(2.0, 0.5, 0.0)
	_ped_health = _burn_ped._health
	_ped_min = _ped_health
	var effects = load("res://scripts/combat/weapon_effects.gd")
	_fire = effects.spawn_fire(_player, _burn_ped.global_position, 2.0)

func _stage_bar() -> void:
	_club = load("res://scenes/interior/nightclub.tscn").instantiate()
	_tree.root.add_child(_club)
	_club.setup(_player)
	var money = _tree.root.get_node_or_null("GlobalMoney")
	money.add(100)
	_bar_money = money.money
	_player.health = 50.0
	var ws = _player.get_node_or_null("WeaponSystem")
	var slot: int = ws.current_slot() if ws != null else -1
	if ws != null:
		ws.select_slot(-1)  # la barra solo atiende desarmado
	_club._near_station = "bar"
	_club.interact()
	_check.call(money.money == _bar_money - 25,
		"la barra de bebidas cobra $25")
	_check.call(_player.health == 75.0,
		"la bebida cura 25 de salud (%d)" % roundi(_player.health))
	if ws != null:
		ws.select_slot(slot)

## El jugador sube al sedán y un barril detona junto a la puerta: el coche
## debe quedar como chatarra, el jugador muerto con ragdoll y el arma bloqueada.
func _stage_death_setup() -> void:
	print("[23] Muerte al explotar el coche: chatarra, ragdoll y hospital")
	var factory = load("res://scripts/vehicle/traffic_factory.gd")
	_death_car = factory.create("sedan")
	_tree.root.add_child(_death_car)
	_death_car.global_position = OPEN_GROUND + Vector3(10.0, 0.0, 0.0)
	_district._enter_vehicle(_death_car)
	_barrel = load("res://scripts/world/explosive_prop.gd").new()
	_tree.root.add_child(_barrel)
	_barrel.global_position = _death_car.global_position + Vector3(1.2, 0.0, 0.0)

## Detona un fotograma después para que el cuerpo físico del sedán ya esté
## registrado en el espacio de física y la onda expansiva lo alcance.
func _stage_detonate() -> void:
	if _wanted != null:
		_wanted.set_stars(2)
	var money = _tree.root.get_node_or_null("GlobalMoney")
	money.add(500)
	_death_money = money.money
	_barrel.detonate()

func _is_death_wreck() -> bool:
	return _death_car != null and is_instance_valid(_death_car) \
		and _death_car.is_in_group("wrecks")

func _stage_death_checks() -> void:
	_check.call(_is_death_wreck(), "el coche calcinado sigue en la escena como chatarra")
	_check.call(_signals.is_player_dead, "el jugador muere dentro del coche")
	var ragdoll = _player.get("_ragdoll")
	_check.call(ragdoll != null and is_instance_valid(ragdoll),
		"se genera el ragdoll de 80 kg en su posición")
	var hud = _district.get_node_or_null("HUD")
	var banner = hud.get_node_or_null("Eliminated") if hud != null else null
	_check.call(banner != null and banner.visible, "el HUD muestra el letrero ELIMINADO")
	var weapons = _player.get_node_or_null("WeaponSystem")
	_signals.shots_fired_recently = false
	var index: int = weapons._current_weapon if weapons != null else 0
	var ammo: int = weapons._weapons[index]["ammo_current"] if weapons != null else -1
	if weapons != null:
		weapons._try_fire()
	var ammo_after: int = weapons._weapons[index]["ammo_current"] if weapons != null else -2
	_check.call(ammo_after == ammo and not _signals.shots_fired_recently,
		"muerto no dispara ni emite aviso de tiro")

func _stage_respawn_checks() -> void:
	_check.call(not _signals.is_player_dead and not _player.is_dead(),
		"tras el temporizador el jugador reaparece vivo")
	_check.call(_player.active and _player.visible and _player.health >= 100.0,
		"vuelve con controles activos y 100 %% de salud")
	_check.call(_wanted != null and _wanted.stars == 0, "el hospital limpia las estrellas")
	var money = _tree.root.get_node_or_null("GlobalMoney")
	_check.call(money.money == _death_money - 100,
		"cobra $100 de gastos médicos (%d)" % money.money)

func _stage_results() -> void:
	var rise: float = _vehicle.global_position.y - _car_y
	_check.call(_lifted > 0 and rise > 0.4,
		"el pulso levanta un auto real (%d cuerpos · +%.1f m)" % [_lifted, rise])
	var burning: bool = _fire != null and is_instance_valid(_fire)
	_check.call(burning, "el Molotov deja fuego persistente en el suelo")
	if _burn_ped != null and is_instance_valid(_burn_ped):
		_check.call(_ped_min <= _ped_health - 9.0,
			"el fuego quema por tick (%.0f→%.0f)" % [_ped_health, _ped_min])

func _cleanup() -> void:
	for child in _tree.root.get_children():
		if child.name.begins_with("Debris"):
			child.free()
	if _fire != null and is_instance_valid(_fire):
		_fire.free()
	if _club != null and is_instance_valid(_club):
		_club.free()
	if _vehicle != null and is_instance_valid(_vehicle):
		_vehicle.free()
	if _death_car != null and is_instance_valid(_death_car):
		_death_car.free()
	# Red de seguridad: la prueba no debe dejar el mundo en cámara lenta.
	Engine.time_scale = 1.0
	_signals.is_player_dead = false
