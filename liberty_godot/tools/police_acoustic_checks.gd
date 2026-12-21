extends Node
## Verificación determinista del puente acústico policial: choques y explosiones
## del jugador, oclusión por muros, testigos y limpieza del calor residual.
## Se ejecuta al final de tools/slice2_smoke.gd vía slice_registry.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const SEDAN_PATH := "res://scenes/vehicle/sedan.tscn"
const PATROL_PATH := "res://scenes/police/police_patrol.tscn"
const EXPLOSION_PATH := "res://scripts/combat/explosion.gd"
## Sitios alejados de la ciudad y entre sí: nadie más puede oír nada.
const OPEN_SITE := Vector3(900.0, 1.0, 900.0)
const WALL_SITE := Vector3(900.0, 1.0, 1500.0)
const WITNESS_SITE := Vector3(1500.0, 1.0, 900.0)
const EMPTY_SITE := Vector3(1500.0, 1.0, 1500.0)
## Física necesaria para que la grilla de IA y los rayos vean los nodos nuevos.
const SETTLE_FRAMES := 8

var _tree: SceneTree = null
var _check: Callable = Callable()
var _done := false
var _ready_frame := -1
var _traffic := TrafficFreeze.new()
var _props: Array[Node] = []
var _signals: Node = null
var _wanted: Node = null
var _player: Node3D = null
var _bridge: Node = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_done = false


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
	_check.call(_bridge != null and _wanted != null and _player != null
		and not bool(_signals.get("is_player_dead")),
		"acústica: el puente policial está montado en la partida")
	if _bridge != null and _wanted != null and _player != null:
		_check_crashes()
		_check_crash_reception()
		_check_explosions()
		_check_walls()
		_check_investigation()
		_check_residual_heat()
		_wanted.call("clear_wanted")
	_cleanup()


func _setup() -> void:
	_ready_frame = Engine.get_physics_frames() + SETTLE_FRAMES
	_signals = _tree.root.get_node_or_null("GlobalSignals")
	_wanted = _tree.root.get_node_or_null("WantedManager")
	_player = _tree.get_first_node_in_group("player") as Node3D
	_bridge = _tree.root.find_child("CrimeAcousticBridge", true, false)
	_traffic.freeze(_tree)
	_listener(&"police", OPEN_SITE + Vector3(20.0, 0.0, 0.0))
	_listener(&"police", WALL_SITE + Vector3(0.0, 0.0, 20.0))
	_listener(&"pedestrians", WITNESS_SITE + Vector3(12.0, 0.0, 0.0))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 12.0, 0.5)
	shape.shape = box
	wall.add_child(shape)
	_tree.root.add_child(wall)
	wall.global_position = WALL_SITE + Vector3(0.0, 0.0, 10.0)
	_props.append(wall)


func _listener(group: StringName, at: Vector3) -> void:
	var node := Node3D.new()
	node.add_to_group(group)
	_tree.root.add_child(node)
	node.global_position = at
	_props.append(node)


func _cleanup() -> void:
	for node in _props:
		node.free()
	_props.clear()
	_traffic.thaw()


func _reset() -> void:
	_wanted.call("clear_wanted")
	_bridge.call("_physics_process", 1.0)


## Choque real de un sedán en `at`: devuelve la amenaza que deja.
func _crash(at: Vector3, delta_v: float, driven := true, fresh := true) -> float:
	if fresh:
		_reset()
	var car: Node3D = load(SEDAN_PATH).instantiate()
	_tree.root.add_child(car)
	car.global_position = at
	var extras: Node = car.get_node("VehicleExtras")
	if driven:
		extras.call("set_driver", _player)
	extras.call("reset_impact")
	extras.call("sample_crash", Vector3(0.0, 0.0, -delta_v), 0.016)
	extras.call("sample_crash", Vector3.ZERO, 0.016)
	car.free()
	return float(_wanted.get("threat"))


func _check_crashes() -> void:
	_check.call(_crash(OPEN_SITE, 5.5) == 0.0, "acústica: un choque de 5,5 m/s no alerta a la patrulla")
	_check.call(_crash(OPEN_SITE, 6.5) > 0.0, "acústica: un choque de 6,5 m/s alerta a la patrulla cercana")
	_check.call(_center_at(OPEN_SITE), "acústica: el choque lleva la búsqueda al punto del impacto")
	_check.call(not bool(_wanted.call("recognized")), "acústica: oír el choque no identifica al jugador")
	_check.call(_crash(OPEN_SITE, 12.0, false) == 0.0, "acústica: el choque de un coche ajeno no culpa al jugador")
	_check_cooldown()


## Dos choques del mismo coche: el segundo solo cuenta pasados 0,75 s.
func _check_cooldown() -> void:
	_reset()
	var car: Node3D = load(SEDAN_PATH).instantiate()
	_tree.root.add_child(car)
	car.global_position = OPEN_SITE
	_signals.call("emit_vehicle_crash", car, 8.0)
	_wanted.call("clear_wanted")
	_bridge.call("_physics_process", 0.7)
	_signals.call("emit_vehicle_crash", car, 8.0)
	var repeated := float(_wanted.get("threat"))
	_bridge.call("_physics_process", 0.1)
	_signals.call("emit_vehicle_crash", car, 8.0)
	_check.call(repeated == 0.0 and float(_wanted.get("threat")) > 0.0,
		"acústica: el mismo coche espera 0,75 s entre choques contabilizados")
	car.free()


func _check_crash_reception() -> void:
	_check.call(_crash(EMPTY_SITE, 12.0) == 0.0, "acústica: un choque fuerte sin nadie cerca no alerta")
	_check.call(_crash(WITNESS_SITE, 12.0) > 0.0, "acústica: un testigo a 12 m delata el choque")
	_check.call(_crash(WALL_SITE, 6.5) == 0.0, "acústica: un muro apaga el choque para la patrulla a 20 m")


func _detonate(at: Vector3, source: Node) -> float:
	_reset()
	load(EXPLOSION_PATH).call("detonate", _bridge, at, 6.0, 180.0, source)
	return float(_wanted.get("threat"))


func _check_explosions() -> void:
	_check.call(_detonate(OPEN_SITE, _player) > 0.0 and _center_at(OPEN_SITE),
		"acústica: la explosión remota alerta en el punto de detonación")
	_check.call(_player.global_position.distance_to(OPEN_SITE) > 100.0,
		"acústica: el jugador estaba lejos de la detonación")
	_check.call(_detonate(OPEN_SITE, _bridge) == 0.0, "acústica: una explosión ajena no culpa al jugador")
	_check.call(_detonate(EMPTY_SITE, _player) == 0.0, "acústica: una explosión que nadie oye no alerta")


func _check_walls() -> void:
	var threat := _detonate(WALL_SITE, _player)
	_check.call(threat > 0.0 and not bool(_wanted.call("recognized")),
		"acústica: la explosión tras un muro se oye pero no activa recognized()")
	_wanted.call("clear_wanted")
	_wanted.call("apply_noise", WALL_SITE, 20.0)
	_check.call(bool(_wanted.call("investigating")) and not bool(_wanted.call("recognized")),
		"acústica: un disparo oído abre investigación sin reconocimiento visual")
	_wanted.call("clear_wanted")
	_wanted.call("apply_witness_load", WALL_SITE, 20.0, 20.0)
	_check.call(bool(_wanted.call("recognized")), "acústica: la llamada al 911 sí identifica al jugador")


## Sin ver al jugador, la patrulla acude al ruido y no a su última posición.
func _check_investigation() -> void:
	_wanted.call("clear_wanted")
	var patrol: Node3D = load(PATROL_PATH).instantiate()
	_tree.root.add_child(patrol)
	patrol.global_position = EMPTY_SITE
	patrol.set("_last_known", _player.global_position)
	patrol.set("_lost_timer", 60.0)
	_wanted.call("report_noise", EMPTY_SITE + Vector3(20.0, 0.0, 0.0))
	var goal: Vector3 = patrol.call("_chase_point", 1, 0.016)
	_check.call(_center_at(goal), "acústica: la patrulla sin visión investiga el punto sonoro")
	patrol.free()


func _check_residual_heat() -> void:
	_wanted.call("clear_wanted")
	_wanted.call("apply_noise", OPEN_SITE, 40.0)
	var heat: RefCounted = _wanted.get("heat_model")
	var before := float(heat.get("heat"))
	_wanted.call("set_stars", 0)
	_check.call(before > 0.0 and float(heat.get("heat")) == 0.0 and float(_wanted.get("threat")) == 0.0,
		"acústica: set_stars(0) limpia el calor residual (había %.2f)" % before)
	_check.call(not bool(_wanted.call("investigating")), "acústica: set_stars(0) cierra la investigación sonora")


func _center_at(point: Vector3) -> bool:
	return (_wanted.call("search_center") as Vector3).distance_to(point) < 0.1
