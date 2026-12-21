extends Node
## Verificación determinista del robo con testigos y del oído peatonal: sin
## nadie delante no hay delito, la policía lo castiga, un peatón llama al 911 y
## los muros apagan disparos y explosiones. Va al final de slice2_smoke.gd.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const PEDESTRIAN_PATH := "res://scenes/pedestrian/pedestrian.tscn"
const TRAITS_PATH := "res://scripts/pedestrian/pedestrian_traits.gd"
## Sitios alejados de la ciudad y entre sí: nadie más puede ver ni oír nada.
const EMPTY_SITE := Vector3(1500.0, 1.0, 1500.0)
const COP_SITE := Vector3(900.0, 1.0, 900.0)
const COP_WALL_SITE := Vector3(900.0, 1.0, 1500.0)
const WITNESS_SITE := Vector3(1500.0, 1.0, 900.0)
const WITNESS_WALL_SITE := Vector3(1500.0, 1.0, 2100.0)
const SHOT_SITE := Vector3(2100.0, 1.0, 900.0)
const SHOT_WALL_SITE := Vector3(2100.0, 1.0, 1500.0)
const PISTOL := 0  # 70 m al aire libre, unos 25 m tras un muro
const EAR_OFFSET := Vector3(0.0, 0.0, 30.0)
const SETTLE_FRAMES := 8  # la grilla de IA y los rayos ven los nodos nuevos

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _ready_frame := -1
var _traffic := TrafficFreeze.new()
var _props: Array[Node] = []
var _signals: Node = null
var _wanted: Node = null
var _player: Node3D = null
var _calls: Node = null
var _witness: Node3D = null
var _open_ped: Node3D = null
var _wall_ped: Node3D = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	if _ready_frame < 0:
		_setup()
		return
	if Engine.get_physics_frames() < _ready_frame:
		return
	_done = true
	var mounted: bool = _wanted != null and _player != null and _calls != null \
		and _district.get("_vehicle") == null and not bool(_signals.get("is_player_dead"))
	_check.call(mounted, "robo: el jugador está a pie y los testigos montados")
	if mounted:
		_check_unseen_theft()
		_check_police_theft()
		_check_witness_call()
		_check_shots()
		_check_polled_shots()
		_check_blasts()
		_reset()
	_cleanup()


func _setup() -> void:
	_ready_frame = Engine.get_physics_frames() + SETTLE_FRAMES
	_signals = _tree.root.get_node_or_null("GlobalSignals")
	_wanted = _tree.root.get_node_or_null("WantedManager")
	_player = _tree.get_first_node_in_group("player") as Node3D
	_calls = _tree.root.find_child("WitnessSystem", true, false)
	_traffic.freeze(_tree)
	_watcher(&"police", COP_SITE + Vector3(20.0, 0.0, 0.0))
	_watcher(&"police", COP_WALL_SITE + Vector3(0.0, 0.0, 20.0))
	_witness = _watcher(&"pedestrians", WITNESS_SITE + Vector3(12.0, 0.0, 0.0))
	_watcher(&"pedestrians", WITNESS_WALL_SITE + Vector3(0.0, 0.0, 20.0))
	for site: Vector3 in [COP_WALL_SITE, WITNESS_WALL_SITE, SHOT_WALL_SITE]:
		_wall(site + Vector3(0.0, 0.0, 10.0))
	_open_ped = _pedestrian(SHOT_SITE + EAR_OFFSET)
	_wall_ped = _pedestrian(SHOT_WALL_SITE + EAR_OFFSET)


func _place(node: Node3D, at: Vector3) -> Node3D:
	_tree.root.add_child(node)
	node.global_position = at
	_props.append(node)
	return node


func _watcher(group: StringName, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.add_to_group(group)
	return _place(node, at)


func _wall(at: Vector3) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 12.0, 0.5)
	shape.shape = box
	wall.add_child(shape)
	_place(wall, at)


## Peatón real y miedoso, quieto: solo reacciona cuando el test lo consulta.
func _pedestrian(at: Vector3) -> Node3D:
	var ped := _place(load(PEDESTRIAN_PATH).instantiate(), at)
	ped.set_physics_process(false)
	var traits := Node.new()
	traits.name = "Traits"
	traits.set_script(load(TRAITS_PATH))
	ped.add_child(traits)
	traits.set_process(false)
	traits.call("set_traits", 1.0, 0.0, 0.0)
	return ped


func _cleanup() -> void:
	for node in _props:
		node.free()
	_props.clear()
	_signals.set("shots_fired_recently", false)
	_traffic.thaw()


func _reset() -> void:
	_calls.call("cancel")
	_calls.set("_cooldown", 0.0)
	_wanted.call("clear_wanted")


## Robo completo por la vía del juego de un coche de tráfico en `at`.
func _steal(at: Vector3) -> void:
	_reset()
	var home := _player.global_transform
	var car: Node3D = load(FACTORY_PATH).create("sedan")
	car.get_node("TheftReaction").free()  # sin dueño que baje a pelear (azar)
	_tree.root.add_child(car)
	car.global_position = at
	_district.call("_enter_vehicle", car)
	_district.call("_exit_vehicle")
	car.free()
	_player.global_transform = home


func _stars() -> int:
	return int(_wanted.call("get_stars"))


func _check_unseen_theft() -> void:
	_steal(EMPTY_SITE)
	_check.call(_stars() == 0 and float(_wanted.get("threat")) == 0.0,
		"robo: sin testigos ni policía no hay estrellas ni amenaza")
	_check.call(not bool(_calls.call("is_calling")), "robo: sin testigos nadie llama al 911")


func _check_police_theft() -> void:
	_steal(COP_SITE)
	_check.call(_stars() >= 1, "robo: ante una patrulla con visión sube la búsqueda (%d)" % _stars())
	_steal(COP_WALL_SITE)
	_check.call(_stars() == 0, "robo: una patrulla tras un muro no lo ve")


func _check_witness_call() -> void:
	_steal(WITNESS_WALL_SITE)
	_check.call(not bool(_calls.call("is_calling")), "robo: un peatón tras un muro no llama")
	_steal(WITNESS_SITE)
	_check.call(_calls.call("caller") == _witness and _stars() == 0,
		"robo: el peatón testigo llama al 911 y aún no hay estrellas")
	_calls.call("_process", 4.1)
	_check.call(_stars() >= 1, "robo: la llamada completada sube la búsqueda (%d)" % _stars())
	_steal(WITNESS_SITE)
	var cut := bool(_calls.call("intimidate", _witness))
	_calls.call("_process", 4.1)
	_check.call(cut and _stars() == 0 and not bool(_calls.call("is_calling")),
		"robo: intimidar al testigo a tiempo evita las estrellas")


## ¿Entra en pánico `ped` tras el suceso `cause`? Parte de cero cada vez.
func _panics(ped: Node3D, cause: Callable) -> bool:
	var traits: Node = ped.get_node("Traits")
	ped.set("_state", "walk")
	(traits.get("_memory") as Array).clear()
	cause.call()
	traits.call("_think")
	return ped.call("get_state") == "flee"


func _check_shots() -> void:
	var shot := func(at: Vector3) -> void: _signals.call("emit_shot", at, PISTOL)
	_check.call(_panics(_open_ped, shot.bind(SHOT_SITE)), "oído: un disparo a 30 m sin muros causa pánico")
	_check.call(not _panics(_wall_ped, shot.bind(SHOT_WALL_SITE)), "oído: el mismo disparo tras un muro no")
	_check.call(not _panics(_open_ped, shot.bind(SHOT_SITE - EAR_OFFSET * 2.0)),
		"oído: un disparo a 90 m queda fuera del alcance de la pistola")


## Segunda vía de huida: el sondeo del propio peatón cuando el jugador está cerca.
func _check_polled_shots() -> void:
	var results: Array[bool] = []
	for ped: Node3D in [_open_ped, _wall_ped]:
		var origin := ped.global_position - EAR_OFFSET
		ped.set("_state", "walk")
		ped.set("_player_ref", _place(Node3D.new(), origin))
		_signals.call("emit_shot", origin, PISTOL)
		ped.call("_check_nearby_threats")
		results.append(ped.call("get_state") == "flee")
	_check.call(results[0] and not results[1], "oído: el sondeo de disparos también respeta el muro")


func _check_blasts() -> void:
	var blast := func(at: Vector3) -> void: _signals.call("emit_explosion", at, 2.0, 50.0)
	_check.call(_panics(_open_ped, blast.bind(SHOT_SITE)) and not _panics(_wall_ped, blast.bind(SHOT_WALL_SITE)),
		"oído: una explosión pequeña asusta a 30 m salvo tras un muro")
