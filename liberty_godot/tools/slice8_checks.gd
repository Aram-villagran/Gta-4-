extends Node
## Rebanada 8: manos libres, pitch y ADS de cámara y persecución (A*, acercamiento, reversa).
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd"); const Slice8RagdollRest := preload("res://tools/slice8_ragdoll_rest.gd")
const Slice8Unarmed := preload("res://tools/slice8_unarmed.gd"); const Slice8Melee := preload("res://tools/slice8_melee.gd"); const Slice8Locomotion := preload("res://tools/slice8_locomotion.gd"); const Slice8Triangle := preload("res://tools/slice8_triangle.gd"); const Slice8MeleeSafe := preload("res://tools/slice8_melee_safe.gd"); const Slice8NpcVariety := preload("res://tools/slice8_npc_variety.gd"); const Slice8PlazaChecks := preload("res://tools/slice8_plaza_checks.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd"); const Slice8PatrolHud := preload("res://tools/slice8_patrol_hud.gd"); const Slice8Tactics := preload("res://tools/slice8_tactics.gd")
const Slice8GameplayFixes := preload("res://tools/slice8_gameplay_fixes.gd")
const CityGrid := preload("res://scripts/world/city_grid.gd"); const RoadGraph := preload("res://scripts/world/road_graph.gd")
const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"
## Ruta de prueba entre dos cruces opuestos (una L de 150 × 75 m por el asfalto).
const ROUTE_FROM := Vector3(-100.0, 0.5, -50.0)
const ROUTE_TO := Vector3(50.0, 0.5, 25.0); const ROUTE_LENGTH := 225.0
## Persecución y desatasco sobre un suelo temporal lejos de la ciudad construida.
const STUCK_START := Vector3(700.0, 1.5, 720.0)
const STUCK_PLAYER := Vector3(700.0, 1.0, 700.0)
const STUCK_WALL := Vector3(700.0, 3.0, 718.0)

var _tree: SceneTree = null; var _check: Callable = Callable()
var _signals: Node = null; var _wanted: Node = null; var _district: Node = null
var _player = null; var _rig = null; var _ws = null; var _patrol_hud = Slice8PatrolHud.new(); var _rest = Slice8RagdollRest.new(); var _loco = Slice8Locomotion.new(); var _tri = Slice8Triangle.new()
var _wall: StaticBody3D = null; var _floor: StaticBody3D = null
var _patrol = null; var _muted: Array[Node] = []; var _unarmed = Slice8Unarmed.new(); var _melee = Slice8Melee.new(); var _safe = Slice8MeleeSafe.new(); var _variety = Slice8NpcVariety.new(); var _plazas = Slice8PlazaChecks.new(); var _tactics8 = Slice8Tactics.new()
var _chase_gap := 0.0; var _stuck_gap := 0.0; var _steps: Array = []; var _step := 0; var _wait := 0.0


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree; _check = check_cb; _district = district
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_player = tree.get_first_node_in_group("player")
	_rig = tree.get_first_node_in_group("camera")
	if _player != null: _ws = _player.get_node_or_null("WeaponSystem")
	_patrol_hud.setup(tree, district, _player, check_cb); _rest.setup(tree, _player, check_cb); _loco.setup(tree, district, _player, check_cb); _tri.setup(tree, district, _player, check_cb)
	_unarmed.setup(tree, _player, _ws, check_cb); _melee.setup(tree, _player, _ws, check_cb); _safe.setup(tree, _player, _ws, check_cb); _variety.setup(tree, _player, _ws, check_cb); _plazas.setup(tree, _player, _ws, check_cb)
	_steps = [
		[_unarmed.default_step, 0.2], [_unarmed.key_one_step, 0.2], [_unarmed.key_two_step, 0.1],
		[_melee.start_step, 0.2], [_melee.jab_step, 0.4], [_melee.cross_step, 0.55], [_melee.hook_step, 0.5],
		[_melee.lethal_step, 0.25], [_melee.ragdoll_step, 0.9], [_melee.recover_step, 0.1]] + _safe.steps() + _variety.steps() + _plazas.steps() + [
		[_patrol_hud.board_step, 1.5], [_patrol_hud.ride_step, 1.4], [_patrol_hud.exit_step, 0.1],
		[_rest.spawn_step, 0.5], [_rest.motion_step, 4.0], [_rest.wait_rest_step, 0.0], [_rest.settle_step, 0.6], [_rest.still_step, 0.1]] + _loco.steps() + _tri.steps() + [
		[_pitch_up, 0.8], [_pitch_down, 0.8], [_pitch_check, 0.7], [_rifle_ads, 0.7], [_sniper_zoom, 0.1], [_wall_setup, 0.7],
		[_wall_clear, 0.7], [_look_up_wall, 0.1], [_pursuit, 0.2],
		[_chase_setup, 10.0], [_chase_check, 0.1], [_stuck_setup, 1.3],
		[_stuck_check, 1.6], [_stuck_free, 0.1], [_tactics8.run.bind(_tree, _check), 0.1], [Slice8GameplayFixes.run.bind(_tree, _check), 0.1], [_cleanup, 0.0],
	]


func finished() -> bool: return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0


func advance(delta: float) -> void:
	if _check.is_null():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		if (step[0] as Callable).call() == &"retry": _step -= 1; _wait = 0.1; return  # el paso pide reintentar
		_wait = step[1]
		if _wait > 0.0:
			return


func _pitch_up() -> void:
	print("[42] Pitch de la cámara: ±70° sin invertir")
	_check.call(_rig != null, "el distrito monta la cámara de persecución")
	if _rig != null:
		_rig.look_vertical(-100000.0)


func _pitch_down() -> void:
	if _rig == null:
		return
	var up: float = _rig.pitch_degrees()
	_check.call(up >= 69.5 and up <= 70.5, "el ratón hacia arriba llega a +70° (%+.1f)" % up)
	_rig.look_vertical(100000.0)


func _pitch_check() -> void:
	if _rig == null:
		return
	var down: float = _rig.pitch_degrees()
	_check.call(down <= -69.5 and down >= -70.5, "el ratón hacia abajo llega a −70° (%+.1f)" % down)
	_check.call(absf(down) <= 70.5, "el pitch no pasa del tope (%.1f)" % absf(down))
	_aim_rifle()


func _aim_rifle() -> void:
	if _signals != null:
		_signals.ui_blocking = true
	if _ws != null:
		_ws._aiming = true
		_ws._switch_weapon(WeaponDefs.RIFLE)


func _rifle_ads() -> void:
	print("[43] Apuntado del rifle: FOV 50° y menos dispersión")
	if _rig == null or _ws == null:
		return
	var fov: float = _rig.camera.fov
	_check.call(absf(fov - 50.0) <= 0.5, "el rifle en ADS deja el FOV en 50° (%.1f)" % fov)
	var hip: float = float(WeaponDefs.DEFS[WeaponDefs.RIFLE]["spread"])
	var aimed: float = _ws.effective_spread()
	_check.call(aimed < hip, "apuntando la dispersión baja de %.4f a %.4f" % [hip, aimed])
	_ws._switch_weapon(WeaponDefs.SNIPER)


func _sniper_zoom() -> void:
	print("[44] El francotirador sigue haciendo zoom")
	if _ws == null or _rig == null:
		return
	var fov: float = _rig.camera.fov
	_check.call(fov < 40.0, "el francotirador acerca la vista (FOV %.1f)" % fov)
	_ws._ads.adjust_zoom(0.8)
	_check.call(_ws.fov_target(68.0) < 30.0,
		"la rueda sube el zoom a %.1f×" % _ws._ads.zoom())
	_aim_stopped()


func _aim_stopped() -> void:
	if _signals != null:
		_signals.ui_blocking = false
	if _ws != null:
		_ws._aiming = false
		_ws._switch_weapon(WeaponDefs.PISTOL)


func _make_wall(wall_name: String, size: Vector3, position3: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = wall_name
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = size
	shape.shape = box
	body.add_child(shape)
	_tree.root.add_child(body)
	body.global_position = position3
	return body


func _wall_setup() -> void:
	print("[45] Pared detrás: la cámara no la atraviesa")
	if _rig == null or _player == null:
		return
	_rig._pitch_target = 0.0
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	_player.rotation.y = 0.0
	_wall = _make_wall("Slice8Wall", Vector3(10.0, 6.0, 0.5), Vector3(0.0, 3.0, 2.4))
	_rig.set_target(_player, false)


func _wall_clear() -> void:
	if _rig == null or _player == null:
		return
	var camera: Camera3D = _rig.camera
	var arm_length: float = camera.global_position.distance_to(_rig.global_position)
	# La longitud libre no es fija: el tráfico puede empujar al jugador y alejarlo
	# de la pared, así que comparamos con el muelle, no con un valor absoluto.
	var free_length: float = float(_rig.get("_free_length"))
	_check.call(arm_length < free_length - 0.2,
		"con la pared detrás el brazo se acorta (%.2f < %.2f m)" % [arm_length, free_length])
	_check.call(_ray_clear(camera.global_position), "la cámara no queda al otro lado de la pared")
	_rig.look_vertical(-100000.0)


func _look_up_wall() -> void:
	if _rig == null or _player == null:
		return
	var camera: Camera3D = _rig.camera
	var floor_y := _floor_under_player()
	_check.call(camera.global_position.y >= floor_y + 0.2,
		"mirando arriba la cámara no baja del suelo (y=%.2f, suelo=%.2f)" % [camera.global_position.y, floor_y])
	_check.call(camera.global_position.distance_to(_player.global_position) < 4.6,
		"el brazo no se dispara al mirar arriba (%.2f m)" % camera.global_position.distance_to(_player.global_position))
	_check.call(_ray_clear(camera.global_position),
		"tampoco atraviesa la pared al mirar arriba")
	_cleanup()


## ¿El tramo hombro→cámara está libre de geometría?
func _ray_clear(camera_pos: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(_rig.global_position, camera_pos, 1, [_player.get_rid()])
	var hit: Dictionary = _rig.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _floor_under_player() -> float:
	var query := PhysicsRayQueryParameters3D.create(
		_player.global_position + Vector3.UP * 2.0,
		_player.global_position + Vector3.DOWN * 4.0, 1, [_player.get_rid()])
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else _player.global_position.y


## El callejero lleva la ruta por los cruces y la patrulla lejana se guía por
## ella en lugar de embestir la manzana que tiene delante.
func _pursuit() -> void:
	print("[46] Persecución policial por el callejero")
	var route := RoadGraph.route(ROUTE_FROM, ROUTE_TO)
	var length := 0.0
	var on_street := not route.is_empty()
	for i in route.size():
		var previous: Vector3 = ROUTE_FROM if i == 0 else route[i - 1]
		length += previous.distance_to(route[i])
		on_street = on_street and CityGrid.on_street(route[i], 0.01)
	_check.call(on_street and route.size() >= 2,
		"la ruta va de esquina en esquina por el asfalto (%d puntos)" % route.size())
	_check.call(absf(length - ROUTE_LENGTH) < 1.0, "la ruta mide lo mismo que una L por las calles (%.1f m)" % length)
	# El resto de la policía se aparta: la medida es de una sola patrulla.
	for node_name in ["PoliceSpawner", "PoliceEscalation"]:
		var system: Node = _district.get_node_or_null(node_name)
		if system != null: _muted.append(system); system.process_mode = Node.PROCESS_MODE_DISABLED
	if _wanted != null:
		_wanted.set_stars(3)
	_patrol = load(PATROL_SCENE).instantiate()
	_tree.root.add_child(_patrol)
	_patrol.global_position = ROUTE_FROM + Vector3.UP  # a ras se clava en el suelo
	_patrol._player_ref = _player; _patrol._max_officers = 0
	# Suelo temporal fuera de la ciudad: zona despejada, sin tráfico ni manzanas.
	_floor = _make_wall("Slice8Floor", Vector3(160.0, 0.4, 160.0), Vector3(700.0, -0.2, 700.0))
	_player.global_position = STUCK_PLAYER
	_patrol._last_known = _player.global_position
	_patrol._update_ai(0.0, 0.016)
	var aim: Vector3 = _patrol._aim_point
	_check.call(aim.distance_to(_player.global_position) > 1.0
		and CityGrid.on_street(aim, 0.01),
		"la patrulla lejana apunta a una esquina, no en línea recta (%s)" % aim)
	# Mirando ya a la primera esquina: sin giro de 180° en mitad del cruce.
	var to_aim: Vector3 = aim - _patrol.global_position
	_patrol.rotation.y = atan2(-to_aim.x, -to_aim.z)


func _chase_setup() -> void:
	print("[47] A 3 estrellas la patrulla acorta la distancia")
	if _patrol == null or _player == null: return
	_patrol.global_transform = Transform3D(Basis(), Vector3(700.0, 1.5, 726.0))
	_patrol.linear_velocity = Vector3.ZERO; _patrol.angular_velocity = Vector3.ZERO
	_patrol._has_los = true; _patrol._last_known = _player.global_position
	_patrol._reverse_timer = 0.0; _patrol._stuck_timer = 0.0
	_chase_gap = _patrol.global_position.distance_to(_player.global_position)


func _chase_check() -> void:
	if _patrol == null or _player == null: return
	var gap: float = _patrol.global_position.distance_to(_player.global_position)
	_check.call(gap < _chase_gap - 5.0, "en 10 s la distancia al jugador baja de %.1f a %.1f m" % [_chase_gap, gap])


## Atorada contra una pared: la IA debe meter reversa a los 3 s y soltarse.
func _stuck_setup() -> void:
	print("[48] Patrulla atorada: entra en reversa y se libera")
	if _patrol == null or _player == null: return
	_patrol.global_transform = Transform3D(Basis(), STUCK_START)
	_patrol.linear_velocity = Vector3.ZERO; _patrol.angular_velocity = Vector3.ZERO
	_player.global_position = STUCK_PLAYER
	# A menos de 28 m la patrulla va en línea recta al jugador, sin callejero.
	_patrol._last_known = STUCK_PLAYER; _patrol._has_los = true
	_patrol._lost_timer = 0.0
	# Pegado a la pared: sin velocidad de impacto que reinicie la cuenta.
	_patrol._stuck_timer = 2.0
	_patrol._reverse_timer = 0.0
	_wall = _make_wall("Slice8StuckWall", Vector3(16.0, 6.0, 0.5), STUCK_WALL)
	_stuck_gap = _patrol.global_position.distance_to(_wall.global_position)


func _stuck_check() -> void:
	if _patrol == null: return
	_check.call(_patrol._reverse_timer > 0.0, "atorada contra la pared entra en reversa tras 3 s sin avanzar")


func _stuck_free() -> void:
	if _patrol == null or _wall == null: return
	var gap: float = _patrol.global_position.distance_to(_wall.global_position)
	_check.call(_patrol._reverse_timer <= 0.0 and gap > _stuck_gap + 0.3, "la reversa la saca de la pared (%.2f → %.2f m)" % [_stuck_gap, gap])


func _cleanup() -> void:
	if _patrol != null and is_instance_valid(_patrol): _patrol.free()
	_patrol = null
	if _wall != null and is_instance_valid(_wall): _wall.free()
	_wall = null
	if _floor != null and is_instance_valid(_floor): _floor.free()
	_floor = null
	for system in _muted:
		if is_instance_valid(system): system.process_mode = Node.PROCESS_MODE_INHERIT
	_muted.clear()
	if _wanted != null:
		_wanted.set_stars(0)
	if _signals != null:
		_signals.ui_blocking = false
	if _ws != null:
		_ws._aiming = false
		_ws._switch_weapon(WeaponDefs.PISTOL)
	MouseLook.reset()
	if _rig != null:
		_rig._pitch_target = 0.0
		_rig._pitch = 0.0
	if _player != null:
		_player.global_position = Vector3(0.0, 1.0, 0.0)
