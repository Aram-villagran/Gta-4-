extends Node
## Hito 6: cobertura con el jugador y los oficiales reales. Cubierto no llega el tiro de
## frente, asomado llega una parte, por la espalda entero. En CÓDIGO 4 los oficiales se
## reparten los muros y no disparan a través de un compañero.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
## Se carga en marcha: al precompilar la suite aún no existen los autoloads.
const DEPLOYER_PATH := "res://scripts/police/officer_deployer.gd"
const Controller := preload("res://scripts/combat/tactical_cover_controller.gd")
const Checks := preload("res://tools/h6_tactical_cover_checks.gd")
const PLENTY := 5000.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _stage: Stage = null
var _player: CharacterBody3D = null
var _wanted: Node = null
var _cover: Node = null
var _home := Vector3.ZERO
var _health := 0.0
## Sobre la losa del escenario, que cuelga del cruce elegido y no del origen.
var _spot := Vector3.ZERO


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H6C] Cobertura táctica y fuego de escuadra")
	var failures := Checks.run_all()
	_check.call(failures.is_empty(), "solvers de cobertura y línea de fuego %s" % [failures])
	_wanted = _tree.root.get_node(^"WantedManager")
	_player = _tree.get_first_node_in_group(&"player")
	_cover = _player.get_node_or_null(^"PlayerCover")
	_home = _player.global_position
	_health = _player.health
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	_spot = _stage.center + Vector3(60.0, Stage.FLOOR_Y + 0.05, 0.0)
	_wanted.clear_wanted()
	_player.health = PLENTY
	await _player_cover()
	await _losing_cover()
	await _squad()
	_wanted.clear_wanted()
	_stage.clear()
	_player.velocity = Vector3.ZERO
	_player.global_position = _home
	_player.health = _health
	freeze.thaw()
	await _wait(2)
	_done = true


func _wait(frames: int) -> void:
	for i in frames:
		await _tree.physics_frame


func _put_player() -> void:
	if _player.is_in_cover():
		_player.toggle_cover()
	_player.velocity = Vector3.ZERO
	_player.global_position = _spot
	await _wait(5)


func _wall(at: Vector3, width: float) -> Node3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(width, 0.9, 0.4)
	var wall := StaticBody3D.new()
	wall.add_child(shape)
	return _stage.place(wall, at + Vector3.UP * 0.45)


func _officer(offset: Vector3, thinking: bool) -> Node3D:
	var officer: Node3D = load(DEPLOYER_PATH).spawn_at(_tree.root, _player, _spot + offset)
	officer.set_physics_process(thinking)
	return officer


## Vida y chaleco que quita un disparo real del oficial.
func _shot(officer: Node3D) -> float:
	var before: float = _player.health + _player.armor
	officer._shoot_at_target()
	return before - (_player.health + _player.armor)


func _player_cover() -> void:
	await _put_player()
	_wanted.set_stars(1)
	var officer := _officer(Vector3(0.0, 0.0, -10.0), false)
	await _wait(2)
	var open := _shot(officer)
	_player.toggle_cover()
	_check.call(_player.is_in_cover() and not _cover.cover.in_cover and open > 0.0,
		"sin muro, C solo agacha y el tiro llega entero (%.1f)" % open)
	_player.toggle_cover()
	var wall := _wall(_spot + Vector3(0.0, 0.0, -1.0), 4.0)
	await _wait(2)
	_player.toggle_cover()
	var weapon: Node = _player.get_node(^"WeaponSystem")
	_check.call(_cover.cover.in_cover and weapon._ads.cover_mult < 1.0,
		"junto a un muro, C cubre y estabiliza el arma")
	await _wait(2)
	_check.call(is_zero_approx(_shot(officer)), "cubierto, el tiro de frente no llega")
	weapon._fire_timer = 1.0
	await _wait(2)
	var peeking := _shot(officer)
	_check.call(absf(peeking / open - Controller.EXPOSURE_PEEKING) < 0.02,
		"asomado llega una parte (%.1f de %.1f)" % [peeking, open])
	weapon._fire_timer = 0.0
	await _wait(40)
	_check.call(_cover.cover.in_cover and not _cover.cover.is_peeking,
		"al dejar de disparar vuelve a cubrirse")
	officer.global_position = _spot + Vector3(0.0, 0.0, 8.0)
	var behind := _shot(officer)
	_check.call(is_equal_approx(behind, open), "por la espalda llega entero (%.1f)" % behind)
	officer.free()
	wall.free()


func _losing_cover() -> void:
	await _put_player()
	var officer := _officer(Vector3(0.0, 0.0, -10.0), false)
	var wall := _wall(_spot + Vector3(0.0, 0.0, -1.0), 4.0)
	await _wait(2)
	_player.toggle_cover()
	var engaged: bool = _cover.cover.in_cover
	officer.global_position = _spot + Vector3(10.0, 0.0, 0.0)
	await _wait(30)
	_check.call(engaged and not _cover.cover.in_cover, "un flanqueo rompe la cobertura")
	officer.global_position = _spot + Vector3(0.0, 0.0, -10.0)
	_player.toggle_cover()
	_player.toggle_cover()
	engaged = _cover.cover.in_cover
	wall.free()
	await _wait(30)
	_check.call(engaged and not _cover.cover.in_cover, "sin el muro no queda cobertura")
	officer.free()


func _squad() -> void:
	await _put_player()
	var shooter := _officer(Vector3(0.0, 0.0, -10.0), false)
	var mate := _officer(Vector3(0.6, 0.0, -5.0), false)
	await _wait(2)
	var loose := _shot(shooter)
	_wanted.set_stars(4)
	var held := _shot(shooter)
	mate.global_position.x += 4.0
	var clear := _shot(shooter)
	_check.call(loose > 0.0 and is_zero_approx(held) and clear > 0.0,
		"en CÓDIGO 4 no dispara con un compañero en medio (%.1f, %.1f, %.1f)" % [loose, held, clear])
	shooter.free()
	mate.free()
	_wall(_spot + Vector3(0.0, 0.0, -13.0), 16.0)
	var first := _officer(Vector3(-0.5, 0.0, -16.0), true)
	var second := _officer(Vector3(0.8, 0.0, -16.0), true)
	await _wait(240)
	var a: RefCounted = first._squad.cover
	var b: RefCounted = second._squad.cover
	var gap: float = a.anchor_pos.distance_to(b.anchor_pos)
	_check.call(a.in_cover and b.in_cover and gap >= Controller.MIN_SQUAD_SPACING_M,
		"los dos oficiales se cubren separados (%.1f m)" % gap)
	_check.call(_settled(first) and _settled(second), "llegan a su puesto y se quedan en él")
	_wanted.set_stars(1)
	await _wait(30)
	_check.call(not a.in_cover and not b.in_cover, "por debajo de CÓDIGO 4 lo abandonan")
	first.free()
	second.free()


func _settled(officer: Node3D) -> bool:
	var away: Vector3 = officer.global_position - officer._squad.cover.anchor_pos
	return Vector2(away.x, away.z).length() < 0.6
