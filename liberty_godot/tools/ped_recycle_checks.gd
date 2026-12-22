extends SceneTree
## Reciclaje de peatones con el jugador dentro y fuera del núcleo: no debe repetirse en cada tick.
## Uso: godot --headless --path liberty_godot --script res://tools/ped_recycle_checks.gd

const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const TICKS := 120
const JUMP_M := 5.0

var _ped: CharacterBody3D = null
var _player := Node3D.new()
var _fails: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_player.add_to_group("player")
	root.add_child(_player)
	_ped = load(PED_SCENE).instantiate()
	root.add_child(_ped)
	var far := await _jumps(Vector3(300.0, 1.0, 40.0), Vector3.ZERO)
	_expect(far == 1, "jugador a 300 m: se recicla una sola vez en su barrio (hubo %d)" % far)
	var under := await _jumps(Vector3(0.0, -200.0, 0.0), Vector3.ZERO)
	_expect(under == 0, "jugador en un interior: ningún teletransporte (hubo %d)" % under)
	var near := await _jumps(Vector3(0.0, 1.0, 0.0), Vector3(400.0, 1.0, 0.0))
	_expect(near == 1, "jugador en el núcleo: se recicla una sola vez (hubo %d)" % near)
	# A 180 m solo parte de las manzanas queda a tiro: acaba en una y no salta más.
	var edge := await _jumps(Vector3(180.0, 1.0, 0.0), Vector3(-75.0, 1.0, 0.0))
	_expect(edge == 1, "jugador en el borde: se recicla una sola vez (hubo %d)" % edge)
	_expect(_ped.global_position.distance_to(_player.global_position) <= _ped.RECYCLE_DISTANCE,
		"reaparece dentro del alcance del jugador")
	print("PED_RECYCLE_CHECKS: %s" % ("OK" if _fails.is_empty() else "FAIL %s" % [_fails]))
	quit(0 if _fails.is_empty() else 1)


## Saltos de más de JUMP_M en un tick durante TICKS, con jugador y peatón recolocados.
func _jumps(player_pos: Vector3, ped_pos: Vector3) -> int:
	_player.global_position = player_pos
	_ped.global_position = ped_pos
	var last := ped_pos
	var jumps := 0
	for _i in TICKS:
		await physics_frame
		if _ped.global_position.distance_to(last) > JUMP_M:
			jumps += 1
		last = _ped.global_position
	return jumps


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fails.append(label)
		printerr("FAIL: " + label)
