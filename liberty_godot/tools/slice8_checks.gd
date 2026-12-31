extends Node
## Rebanada 8: manos libres, pitch y ADS de cámara y persecución (A*, acercamiento, reversa).
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const Slice8RagdollRest := preload("res://tools/slice8_ragdoll_rest.gd")
const Slice8Unarmed := preload("res://tools/slice8_unarmed.gd")
const Slice8Melee := preload("res://tools/slice8_melee.gd")
const Slice8Locomotion := preload("res://tools/slice8_locomotion.gd")
const Slice8Triangle := preload("res://tools/slice8_triangle.gd")
const Slice8MeleeSafe := preload("res://tools/slice8_melee_safe.gd")
const Slice8NpcVariety := preload("res://tools/slice8_npc_variety.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")
const Slice8PatrolHud := preload("res://tools/slice8_patrol_hud.gd")
const Slice8Tactics := preload("res://tools/slice8_tactics.gd")
const Slice8GameplayFixes := preload("res://tools/slice8_gameplay_fixes.gd")
## Acera este de la avenida, cerca del punto de partida.
const HOME := Vector3(16.0, 1.0, 5400.0)
const Slice8Pursuit := preload("res://tools/slice8_pursuit.gd")

var _tree: SceneTree = null
var _check: Callable = Callable()
var _signals: Node = null
var _wanted: Node = null
var _player = null
var _rig = null
var _ws = null
var _patrol_hud = Slice8PatrolHud.new()
var _rest = Slice8RagdollRest.new()
var _loco = Slice8Locomotion.new()
var _tri = Slice8Triangle.new()
var _wall: StaticBody3D = null
var _hunt = Slice8Pursuit.new()
var _unarmed = Slice8Unarmed.new()
var _melee = Slice8Melee.new()
var _safe = Slice8MeleeSafe.new()
var _variety = Slice8NpcVariety.new()
var _tactics8 = Slice8Tactics.new()
var _steps: Array = []
var _step := 0
var _wait := 0.0


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_player = tree.get_first_node_in_group("player")
	_rig = tree.get_first_node_in_group("camera")
	if _player != null: _ws = _player.get_node_or_null("WeaponSystem")
	_patrol_hud.setup(tree, district, _player, check_cb)
	_rest.setup(tree, _player, check_cb)
	_loco.setup(tree, district, _player, check_cb)
	_tri.setup(tree, district, _player, check_cb)
	_hunt.setup(tree, district, _player, check_cb)
	_unarmed.setup(tree, _player, _ws, check_cb)
	_melee.setup(tree, _player, _ws, check_cb)
	_safe.setup(tree, _player, _ws, check_cb)
	_variety.setup(tree, _player, _ws, check_cb)
	_steps = [
		[_unarmed.default_step, 0.2], [_unarmed.key_one_step, 0.2], [_unarmed.key_two_step, 0.1],
		[_melee.start_step, 0.2], [_melee.jab_step, 0.4], [_melee.cross_step, 0.55], [_melee.hook_step, 0.5],
		[_melee.lethal_step, 0.25], [_melee.ragdoll_step, 0.9], [_melee.recover_step, 0.1]] + _safe.steps() + _variety.steps() + [
		[_patrol_hud.board_step, 1.5], [_patrol_hud.ride_step, 1.4], [_patrol_hud.exit_step, 0.1],
		[_rest.spawn_step, 0.5], [_rest.motion_step, 4.0], [_rest.wait_rest_step, 0.0], [_rest.settle_step, 0.6], [_rest.still_step, 0.1]] + _loco.steps() + _tri.steps() + [
		[_pitch_up, 0.8], [_pitch_down, 0.8], [_pitch_check, 0.7], [_rifle_ads, 0.7], [_sniper_zoom, 0.1], [_wall_setup, 0.7],
		[_wall_clear, 0.7], [_look_up_wall, 0.1],] + _hunt.steps() + [
		[_tactics8.run.bind(_tree, _check), 0.1], [Slice8GameplayFixes.run.bind(_tree, _check), 0.1], [_cleanup, 0.0],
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
		if (step[0] as Callable).call() == &"retry":
			_step -= 1
			_wait = 0.1
			return  # el paso pide reintentar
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
		_signals.push_ui_block()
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
		_signals.pop_ui_block()
	if _ws != null:
		_ws._aiming = false
		_ws._switch_weapon(WeaponDefs.PISTOL)


func _make_wall(wall_name: String, size: Vector3, position3: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = wall_name
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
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
	_player.global_position = HOME
	_player.rotation.y = 0.0
	_wall = _make_wall("Slice8Wall", Vector3(10.0, 6.0, 0.5), HOME + Vector3(0.0, 2.0, 2.4))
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


func _cleanup() -> void:
	_hunt.clear()
	if _wall != null and is_instance_valid(_wall): _wall.free()
	_wall = null
	if _wanted != null:
		_wanted.set_stars(0)
	if _signals != null:
		_signals.ui_blocking = 0
	if _ws != null:
		_ws._aiming = false
		_ws._switch_weapon(WeaponDefs.PISTOL)
	MouseLook.reset()
	if _rig != null:
		_rig._pitch_target = 0.0
		_rig._pitch = 0.0
	if _player != null:
		_player.global_position = HOME
