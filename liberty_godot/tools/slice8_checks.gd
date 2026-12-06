extends Node
## Rebanada 8: pitch de la cámara (±70°), apuntado (ADS) del rifle, zoom del
## francotirador y colisión de la cámara con las paredes.
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")
const PursuitPath := preload("res://scripts/police/pursuit_path.gd")
const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"
## Calles y medida esperada de la ruta de prueba (L de 150 × 75 m).
const STREETS_X: Array[float] = [-100.0, -50.0, 0.0, 50.0, 100.0]
const STREETS_Z: Array[float] = [-75.0, -25.0, 25.0, 75.0]
const ROUTE_FROM := Vector3(-100.0, 0.5, -50.0)
const ROUTE_TO := Vector3(50.0, 0.5, 25.0)
const ROUTE_LENGTH := 225.0

var _tree: SceneTree = null; var _check: Callable = Callable()
var _signals: Node = null
var _player = null; var _rig = null; var _ws = null
var _wall: StaticBody3D = null
var _patrol = null
var _route := PackedVector3Array()
var _steps: Array = []; var _step := 0; var _wait := 0.0


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree; _check = check_cb
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_player = tree.get_first_node_in_group("player")
	_rig = tree.get_first_node_in_group("camera")
	if _player != null:
		_ws = _player.get_node_or_null("WeaponSystem")
	_steps = [
		[_pitch_up, 0.8], [_pitch_down, 0.8], [_pitch_check, 0.7],
		[_rifle_ads, 0.7], [_sniper_zoom, 0.1], [_wall_setup, 0.7],
		[_wall_clear, 0.7], [_look_up_wall, 0.1], [_pursuit, 0.1],
		[_cleanup, 0.0],
	]


func finished() -> bool:
	return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0


func advance(delta: float) -> void:
	if _check.is_null():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		(step[0] as Callable).call()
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


func _wall_setup() -> void:
	print("[45] Pared detrás: la cámara no la atraviesa")
	if _rig == null or _player == null:
		return
	_rig._pitch_target = 0.0
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	_player.rotation.y = 0.0
	_wall = StaticBody3D.new()
	_wall.name = "Slice8Wall"
	_wall.collision_layer = 1
	_wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 6.0, 0.5)
	shape.shape = box
	_wall.add_child(shape)
	_tree.root.add_child(_wall)
	_wall.global_position = Vector3(0.0, 3.0, 2.4)
	_rig.set_target(_player, false)


func _wall_clear() -> void:
	if _rig == null or _player == null:
		return
	var camera: Camera3D = _rig.camera
	var arm_length: float = camera.global_position.distance_to(_rig.global_position)
	# La longitud libre no es fija: el tráfico puede empujar al jugador y alejarlo
	# de la pared, así que comparamos con el muelle, no con un valor absoluto.
	var free_length: float = _rig.arm.spring_length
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
	var query := PhysicsRayQueryParameters3D.create(
		_rig.global_position, camera_pos, 1, [_player.get_rid()])
	var hit: Dictionary = _rig.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _floor_under_player() -> float:
	var query := PhysicsRayQueryParameters3D.create(
		_player.global_position + Vector3.UP * 2.0,
		_player.global_position + Vector3.DOWN * 4.0, 1, [_player.get_rid()])
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else _player.global_position.y


## El callejero lleva la ruta por las intersecciones y la patrulla lejana se
## guía por ella en lugar de embestir la manzana que tiene delante.
func _pursuit() -> void:
	print("[46] Persecución policial por el callejero")
	_route = PursuitPath.route(ROUTE_FROM, ROUTE_TO)
	var length := 0.0
	var on_street := not _route.is_empty()
	for i in _route.size():
		var previous: Vector3 = ROUTE_FROM if i == 0 else _route[i - 1]
		length += previous.distance_to(_route[i])
		on_street = on_street and _on_street(_route[i])
	_check.call(on_street and _route.size() >= 2,
		"la ruta va de esquina en esquina por el asfalto (%d puntos)" % _route.size())
	_check.call(absf(length - ROUTE_LENGTH) < 1.0,
		"la ruta mide lo mismo que una L por las calles (%.1f m)" % length)
	_patrol = load(PATROL_SCENE).instantiate()
	_tree.root.add_child(_patrol)
	_patrol.global_position = ROUTE_FROM
	_patrol._player_ref = _player
	_player.global_position = ROUTE_TO + Vector3(0.0, 0.5, 0.0)
	_patrol._update_ai(0.0, 0.016)
	var aim: Vector3 = _patrol._aim_point
	_check.call(_on_street(aim) and aim.distance_to(_player.global_position) > 1.0,
		"la patrulla lejana apunta a una esquina, no en línea recta (%s)" % aim)


## ¿El punto cae sobre una línea de calle?
func _on_street(point: Vector3) -> bool:
	for x in STREETS_X:
		if absf(point.x - x) < 0.01:
			return true
	for z in STREETS_Z:
		if absf(point.z - z) < 0.01:
			return true
	return false


func _cleanup() -> void:
	if _patrol != null and is_instance_valid(_patrol):
		_patrol.free()
	_patrol = null
	if _wall != null and is_instance_valid(_wall):
		_wall.free()
	_wall = null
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
