extends RefCounted
## Escenario de h5_vehicle_details_checks.gd: una losa en alto sobre los cruces del
## núcleo, coches de la fábrica, teclas y el seguimiento de los que llegan a un cruce y
## giran (qué direccional encienden, a qué distancia y hacia dónde giran de verdad).

const Signals := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
# Ruta y no preload: compilarla antes de los autoloads rompe el arranque.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const LEFT := Signals.Blink.LEFT
const RIGHT := Signals.Blink.RIGHT
const NONE := Signals.Blink.NONE
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
## Allí no llegan edificios ni peatones, pero la IA ve las mismas calles.
const FLOOR_Y := 120.0
const CAR_Y := FLOOR_Y + 0.8
## La intención se relee cada 0,1 s: margen para olvidar la decisión descartada.
const SETTLE_TICKS := 10

var runs: Array[Dictionary] = []
## Cruce de cuatro salidas largas de Chihuahua sobre el que se hace la prueba.
var node := -1
var center := Vector3.ZERO
var _tree: SceneTree = null
var _props: Array[Node] = []


func _init(tree: SceneTree) -> void:
	_tree = tree
	node = _crossing()
	center = RoadGraph.graph().get_point_position(node) * Vector3(1.0, 0.0, 1.0)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(240.0, 1.0, 240.0)
	var slab := StaticBody3D.new()
	slab.add_child(shape)
	place(slab, center + Vector3(0.0, FLOOR_Y - 0.5, 0.0))


static func _crossing() -> int:
	var astar := RoadGraph.graph()
	for id in astar.get_point_ids():
		var at := astar.get_point_position(id)
		var exits := astar.get_point_connections(id)
		if at.z > 5200.0 and exits.size() == 4 and Array(exits).all(
				func(other: int) -> bool: return astar.get_point_position(other).distance_to(at) > 40.0):
			return id
	return -1


func place(node: Node3D, at: Vector3, yaw: float = 0.0) -> Node3D:
	_tree.root.add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_props.append(node)
	return node


func spawn(at: Vector3, yaw: float = 0.0) -> VehicleBody3D:
	var car: VehicleBody3D = load(FACTORY).create("sedan")
	car.get_node(^"TheftReaction").free()  # sin dueño que baje a pelear (azar)
	return place(car, at, yaw)


func clear() -> void:
	for node in _props:
		if is_instance_valid(node):
			node.queue_free()
	_props.clear()


static func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()  # con la máquina cargada caben varios ticks en un cuadro


## Luces de señal vivas: las del sedán propio cuelgan de VehicleLights.
static func lights(car: Node) -> RefCounted:
	var owner := car.get_node_or_null(^"VehicleVisuals")
	return (owner if owner != null else car.get_node(^"VehicleLights"))._signals


## Energía de las lámparas (freno, reversa, izquierda, derecha): por material en el sedán
## propio y por parámetro de instancia en los del tráfico.
static func lamps(signals: RefCounted) -> Vector4:
	if signals._tail != null:
		return Vector4(signals._tail.emission_energy_multiplier, signals._reverse.emission_energy_multiplier,
			signals._left.emission_energy_multiplier, signals._right.emission_energy_multiplier)
	var value: Variant = signals._nodes[0].get_instance_shader_parameter(&"u_lamps")
	return value if value is Vector4 else Vector4.ZERO


## Coche del tráfico a `gap` metros del cruce, por su carril y a 8 m/s. La decisión es la de
## la IA: se prueban semillas de su ruta hasta la que sale por el lado `want`.
func approach(label: String, gap: float, want: int) -> void:
	var from: int = RoadGraph.graph().get_point_connections(node)[0]
	var start := RoadGraph.graph().get_point_position(from) * Vector3(1.0, 0.0, 1.0)
	var way := Basis.looking_at((center - start).normalized())
	var car := spawn(center)
	var route: LaneRoute = car.route
	var at := Vector3.ZERO
	for seed_value in 4000:
		route.setup(2.0 * car.wheelbase, seed_value)
		at = route.place(from, node, 0 if want == LEFT else 9, start.distance_to(center) - gap)
		if route.after != from and _side({"way": way, "crossing": center}, route.after_point()) == want:
			break
	car.global_transform = Transform3D(way, at + Vector3(0.0, CAR_Y, 0.0))
	car.reset_physics_interpolation()
	car.linear_velocity = route.heading * 8.0
	runs.append({"car": car, "label": label, "crossing": center + Vector3(0.0, CAR_Y, 0.0), "way": way,
		"want": want, "ticks": -1, "warned": 0.0, "wrong": false, "turned": 0.0, "glow": Vector2.ZERO,
		"frozen": false, "done": false})


## Un tick de todos; devuelve true cuando ya pasaron el cruce y van rectos.
func follow() -> bool:
	var all_done := true
	for run in runs:
		if not run["done"]:
			_follow(run)
			all_done = false
	return all_done


func _follow(run: Dictionary) -> void:
	var car = run["car"]
	run["ticks"] += 1
	if run["ticks"] < SETTLE_TICKS:
		return
	var signals := lights(car)
	if signals.blink == run["want"] and run["warned"] == 0.0:
		run["warned"] = car.global_position.distance_to(run["crossing"])
	if not run["wrong"] and signals.blink != NONE and signals.blink != run["want"]:
		print("DBG ", run["label"], " ", signals.blink, " d=", car.global_position.distance_to(run["crossing"]), " from=", car.route.from == node, " turning=", car.route.turning(), " h=", car.route.heading)
	run["wrong"] = run["wrong"] or (signals.blink != NONE and signals.blink != run["want"])
	run["frozen"] = run["frozen"] or car.freeze
	var glow := lamps(signals)
	run["glow"] = run["glow"].max(Vector2(glow.z, glow.w))
	var heading: Vector3 = run["way"].inverse() * -car.global_basis.z
	run["turned"] = atan2(-heading.x, -heading.z)  # positivo, a la izquierda
	# Recto otra vez: ya va por el tramo nuevo y la direccional se apagó sola.
	run["done"] = car.route.from == node and signals.blink == NONE \
		and car.route.heading.dot(-car.global_basis.z) > 0.97


## Lado del destino visto desde el cruce, sin usar el código que se prueba.
func _side(run: Dictionary, next: Vector3) -> int:
	var to: Vector3 = run["way"].inverse() * (next - run["crossing"])
	if absf(to.x) > absf(to.z):
		return LEFT if to.x < 0.0 else RIGHT
	return NONE if to.z < 0.0 else -1


func turned_as_planned(run: Dictionary) -> bool:
	var expected: float = {NONE: 0.0, LEFT: PI * 0.5, RIGHT: -PI * 0.5}[run["want"]]
	return run["done"] and absf(run["turned"] - expected) < 0.35


## El aviso debe llegar antes de la zona de 12 m donde el coche se para o gira, y la lente
## contraria no brillar nunca.
func warned_well(run: Dictionary) -> bool:
	var on := Signals.INDICATOR_ENERGY
	var glow := Vector2(on if run["want"] == LEFT else 0.0, on if run["want"] == RIGHT else 0.0)
	return not run["wrong"] and run["glow"] == glow and (run["want"] == NONE or run["warned"] > 13.0)
