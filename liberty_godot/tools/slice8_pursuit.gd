extends RefCounted
## Persecución policial por el callejero, acercamiento a 3 estrellas y desatasco en
## reversa. Lo monta slice8_checks.gd; el suelo de prueba queda fuera del corredor.

const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"
## Dos cruces de Chihuahua separados por varias calles en ambos ejes.
const ROUTE_NEAR := [Vector3(16.0, 0.0, 5440.0), Vector3(-300.0, 0.0, 5000.0)]
const PAD := Vector3(2000.0, 0.0, 700.0)
const STUCK_START := PAD + Vector3(0.0, 1.5, 20.0)
const STUCK_PLAYER := PAD + Vector3(0.0, 1.0, 0.0)
const STUCK_WALL := PAD + Vector3(0.0, 3.0, 18.0)

var _tree: SceneTree = null
var _check: Callable = Callable()
var _wanted: Node = null
var _district: Node = null
var _player = null
var _patrol = null
var _wall: StaticBody3D = null
var _floor: StaticBody3D = null
var _muted: Array[Node] = []
var _chase_gap := 0.0
var _stuck_gap := 0.0


func setup(tree: SceneTree, district: Node, player, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_player = player
	_check = check_cb
	_wanted = tree.root.get_node_or_null("WantedManager")


func steps() -> Array:
	return [[_pursuit, 0.2], [_chase_setup, 10.0], [_chase_check, 0.1], [_stuck_setup, 1.3],
		[_stuck_check, 1.6], [_stuck_free, 0.1]]


func clear() -> void:
	for node in [_patrol, _wall, _floor]:
		if node != null and is_instance_valid(node):
			node.free()
	_patrol = null
	_wall = null
	_floor = null
	for system in _muted:
		if is_instance_valid(system):
			system.process_mode = Node.PROCESS_MODE_INHERIT
	_muted.clear()


## El callejero lleva la ruta por los cruces y la patrulla lejana se guía por
## ella en lugar de embestir la manzana que tiene delante.
func _pursuit() -> void:
	print("[46] Persecución policial por el callejero")
	var from := RoadGraph.nearest_crossing(ROUTE_NEAR[0])
	var to := RoadGraph.nearest_crossing(ROUTE_NEAR[1])
	var route := RoadGraph.route(from, to)
	var length := 0.0
	var on_street := not route.is_empty()
	for i in route.size():
		var previous: Vector3 = from if i == 0 else route[i - 1]
		length += previous.distance_to(route[i])
		on_street = on_street and CityConfig.on_street(route[i], 0.01)
	_check.call(on_street and route.size() >= 2,
		"la ruta va de esquina en esquina por el asfalto (%d puntos)" % route.size())
	_check.call(route.size() >= 2 and route[-1].distance_to(to) < 1.0
		and length < 1.5 * (absf(to.x - from.x) + absf(to.z - from.z)),
		"la ruta llega al destino sin rodeos (%.1f m)" % length)
	_far_patrol(from)


## Una patrulla sola, lejos del jugador: apunta a una esquina y no a él.
func _far_patrol(from: Vector3) -> void:
	# El resto de la policía se aparta: la medida es de una sola patrulla.
	for node_name in ["PoliceSpawner", "PoliceEscalation"]:
		var system: Node = _district.get_node_or_null(node_name)
		if system != null:
			_muted.append(system)
			system.process_mode = Node.PROCESS_MODE_DISABLED
	if _wanted != null:
		_wanted.set_stars(3)
	_patrol = load(PATROL_SCENE).instantiate()
	_tree.root.add_child(_patrol)
	_patrol.global_position = from + Vector3.UP  # a ras se clava en el suelo
	_patrol._player_ref = _player
	_patrol._max_officers = 0
	_player.global_position = ROUTE_NEAR[1] + Vector3.UP
	_patrol._last_known = _player.global_position
	_patrol._update_ai(0.0, 0.016)
	var aim: Vector3 = _patrol._aim_point
	_check.call(aim.distance_to(_player.global_position) > 1.0
		and CityConfig.on_street(aim, 0.01),
		"la patrulla lejana apunta a una esquina, no en línea recta (%s)" % aim)
	# Mirando ya a la primera esquina: sin giro de 180° en mitad del cruce.
	var to_aim: Vector3 = aim - _patrol.global_position
	_patrol.rotation.y = atan2(-to_aim.x, -to_aim.z)


func _chase_setup() -> void:
	print("[47] A 3 estrellas la patrulla acorta la distancia")
	if _patrol == null or _player == null:
		return
	# Suelo temporal fuera del corredor: zona despejada, sin tráfico.
	_floor = _make_wall("Slice8Floor", Vector3(160.0, 0.4, 160.0), PAD + Vector3(0.0, -0.2, 0.0))
	_player.global_position = STUCK_PLAYER
	_patrol.global_transform = Transform3D(Basis(), PAD + Vector3(0.0, 1.5, 26.0))
	_patrol.linear_velocity = Vector3.ZERO
	_patrol.angular_velocity = Vector3.ZERO
	_patrol._has_los = true
	_patrol._last_known = _player.global_position
	_patrol._reverse_timer = 0.0
	_patrol._stuck_timer = 0.0
	_chase_gap = _patrol.global_position.distance_to(_player.global_position)


func _chase_check() -> void:
	if _patrol == null or _player == null:
		return
	var gap: float = _patrol.global_position.distance_to(_player.global_position)
	_check.call(gap < _chase_gap - 5.0, "en 10 s la distancia al jugador baja de %.1f a %.1f m" % [_chase_gap, gap])


## Atorada contra una pared: la IA debe meter reversa a los 3 s y soltarse.
func _stuck_setup() -> void:
	print("[48] Patrulla atorada: entra en reversa y se libera")
	if _patrol == null or _player == null:
		return
	_patrol.global_transform = Transform3D(Basis(), STUCK_START)
	_patrol.linear_velocity = Vector3.ZERO
	_patrol.angular_velocity = Vector3.ZERO
	_player.global_position = STUCK_PLAYER
	# A menos de 28 m la patrulla va en línea recta al jugador, sin callejero.
	_patrol._last_known = STUCK_PLAYER
	_patrol._has_los = true
	_patrol._lost_timer = 0.0
	# Pegado a la pared: sin velocidad de impacto que reinicie la cuenta.
	_patrol._stuck_timer = 2.0
	_patrol._reverse_timer = 0.0
	_wall = _make_wall("Slice8StuckWall", Vector3(16.0, 6.0, 0.5), STUCK_WALL)
	_stuck_gap = _patrol.global_position.distance_to(_wall.global_position)


func _stuck_check() -> void:
	if _patrol == null:
		return
	_check.call(_patrol._reverse_timer > 0.0, "atorada contra la pared entra en reversa tras 3 s sin avanzar")


func _stuck_free() -> void:
	if _patrol == null or _wall == null:
		return
	var gap: float = _patrol.global_position.distance_to(_wall.global_position)
	_check.call(_patrol._reverse_timer <= 0.0 and gap > _stuck_gap + 0.3, "la reversa la saca de la pared (%.2f → %.2f m)" % [_stuck_gap, gap])


func _make_wall(wall_name: String, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = wall_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_tree.root.add_child(body)
	body.global_position = at
	return body
