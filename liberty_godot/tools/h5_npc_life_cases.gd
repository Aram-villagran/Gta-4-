extends "res://tools/h5_npc_life_steps.gd"
## Casos que encontró la revisión: una colocación de reserva a la vista, el motor
## que se esfuma, la pareja que se queda a medias y las reacciones de peatón.

const Spots := preload("res://scripts/pedestrian/npc_social_spots.gd")
const WEAPON_DAMAGE := 5.0


func run(life: Node, player: Node3D, check_cb: Callable) -> void:
	await super(life, player, check_cb)
	_fallback()
	await _regroup()
	await _pair()
	await _pedestrian_reactions()
	await _regroup()
	_tree.root.get_node("WantedManager").clear_wanted()


## Punto cuya primera colocación no sirve y la segunda está delante de la cámara.
func _fallback() -> void:
	var crew = _crew()
	var post: Transform3D = crew.spot["options"].filter(func(option): return option.origin == crew.at)[0]
	var eye: Vector3 = crew.at + Vector3(6.0, 1.0, 6.0)
	var camera := Camera3D.new()
	_life.add_child(camera)
	var game_camera := _life.get_viewport().get_camera_3d()
	camera.make_current()
	_player.global_position = eye
	_store(crew)
	var options: Array[Transform3D] = [post.translated(Vector3.DOWN * 60.0), post]
	var only: Array[Dictionary] = [{"id": 1, "kind": crew.spot["kind"], "at": options[0].origin, "options": options}]
	_life.set("_home", Vector2i((Vector2(eye.x, eye.z) / Spots.SPACING).floor()))
	_life.set("_spots", only)
	_life.set("_last", eye)
	camera.look_at_from_position(eye, crew.at + Vector3.UP)
	print("DBG0 arr=", _life.get("_arrived"), " tick=", _life.get("_tick"), " hid0=", _life.call("_hidden", options[0].origin, eye, camera), " hid1=", _life.call("_hidden", options[1].origin, eye, camera), " posed=", crew.members[0].posed, _life.get("_home"), " ", CityConfig.chunk_at(eye), " spots=", _life.get("_spots").size())
	_life.call("refresh")
	print("DBG1 spots=", _life.get("_spots").size(), " home=", _life.get("_home"))
	var popped: bool = crew.members[0].posed
	print("DBG pop=", popped, " crews=", _life.call("crews").map(func(c): return c.at))
	_life.get("_blocked").clear()
	camera.look_at_from_position(eye, eye * 2.0 - crew.at - Vector3.UP)
	_life.call("refresh")
	print("DBG2 ", crew.members[0].posed, " eye=", eye, " at=", crew.at)
	_check.call(not popped and crew.members[0].posed,
		"h5 npcs: tampoco aparecen a la vista en la colocación de reserva")
	_store(crew)
	_life.call("_place_engine", crew, post.origin, true)
	var away: bool = _life.call("_movable", crew, eye, camera, false)
	camera.look_at_from_position(eye, crew.at + Vector3.UP)
	_check.call(away and not _life.call("_movable", crew, eye, camera, false),
		"h5 npcs: el motor no se esfuma mientras se le mira")
	_life.call("_place_engine", crew, post.origin, false)
	_life.set("_home", Vector2i(1 << 20, 0))
	game_camera.make_current()
	camera.free()


## Deja a la pareja sin puesto, tranquila y fuera del mapa.
func _store(crew) -> void:
	for npc in crew.members:
		npc.trigger_panic()
		npc._state = "walk"
		npc.global_position = Vector3(0.0, -60.0, 0.0)


func _pair() -> void:
	var crew = _crew()
	crew.members[0].trigger_panic()
	_life.call("refresh")
	_check.call(crew.members[1].get_state() == "flee" and not crew.members[1].posed,
		"h5 npcs: si uno huye, su pareja no se queda sola en el puesto")
	await _regroup()


func _pedestrian_reactions() -> void:
	var crew = _crew()
	var npc: CharacterBody3D = crew.members[0]
	var weapons: Node = _player.get_node("WeaponSystem")
	weapons._hit_target(npc, npc.global_position + Vector3.UP * 0.8, Vector3.UP, Vector3.FORWARD,
		{"damage": WEAPON_DAMAGE, "impulse": 0.0})
	_check.call(is_equal_approx(npc.HEALTH - npc._health, WEAPON_DAMAGE * weapons.HEADSHOT_MULT),
		"h5 npcs: el tiro a la cabeza les duele como a cualquier peatón")
	await _regroup()
	crew = _crew()
	var melee: Node = _player.get_node("PlayerMelee")
	melee._alert_cd = 0.0
	melee._alert(crew.at, null)
	_check.call(crew.members[0].get_state() == "flee", "h5 npcs: huyen de una golpiza al lado")
