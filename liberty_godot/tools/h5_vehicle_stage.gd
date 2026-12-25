extends RefCounted
## Escenario de h5_vehicle_details_checks.gd: una losa en alto sobre los cruces del
## núcleo, coches de la fábrica, teclas y el seguimiento de los que llegan a un cruce y
## giran (qué direccional encienden, a qué distancia y hacia dónde giran de verdad).

const Signals := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
# Ruta y no preload: compilarla antes de los autoloads rompe el arranque.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const LEFT := Signals.Blink.LEFT
const RIGHT := Signals.Blink.RIGHT
const NONE := Signals.Blink.NONE
## Allí no llegan calles, semáforos ni peatones, pero la IA ve la misma rejilla.
const FLOOR_Y := 120.0
const CAR_Y := FLOOR_Y + 0.8
## La intención se relee cada 0,1 s: margen para olvidar la decisión descartada.
const SETTLE_TICKS := 10

var runs: Array[Dictionary] = []
var _tree: SceneTree = null
var _props: Array[Node] = []


func _init(tree: SceneTree) -> void:
	_tree = tree
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(240.0, 1.0, 240.0)
	var slab := StaticBody3D.new()
	slab.add_child(shape)
	place(slab, Vector3(25.0, FLOOR_Y - 0.5, 0.0))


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


## Coche del tráfico a `gap` metros del cruce (x, z), por su carril y a 8 m/s. La decisión
## es la de la IA: si no es `want`, se le pide otra en el tick siguiente (sale de la
## posición), así que no depende de la población ni del azar.
func approach(label: String, x: float, z: float, yaw: float, gap: float, want: int) -> void:
	var way := Basis(Vector3.UP, yaw)
	var crossing := Vector3(x, CAR_Y, z)
	var lane := way * Vector3(3.0, 0.0, 0.0)
	var car := spawn(crossing + lane + way * Vector3(0.0, 0.0, gap), yaw)
	car._target_waypoint = crossing + lane
	car._state_timer = 4.0  # ya lleva rato circulando: parará en este cruce
	car.linear_velocity = way * Vector3(0.0, 0.0, -8.0)
	runs.append({"car": car, "label": label, "crossing": crossing, "way": way, "want": want,
		"ticks": -1, "warned": 0.0, "wrong": false, "turned": 0.0, "glow": Vector2.ZERO,
		"frozen": false, "done": false})


## Llegadas al cruce del borde (-450, -475), donde el sorteo da a veces ese mismo cruce y
## el coche se quedaría dando vueltas: (sorteos así, coches que no logran otro rumbo).
func rim_arrivals() -> Vector2i:
	var car := spawn(Vector3(25.0, CAR_Y, 60.0))
	car.set_physics_process(false)
	car._state_timer = 4.0
	var seen := Vector2i.ZERO
	for i in 200:
		var at := Vector3(-447.0, CAR_Y, -452.0 - float(i) * 0.05)
		if absf(TrafficAI.pick_waypoint(at).x + 450.0) + absf(TrafficAI.pick_waypoint(at).z + 475.0) > 1.0:
			continue
		car._next_crossing = Vector3.INF
		for tick in 20:
			car.global_position = at + Vector3(0.0, 0.0, -0.1 * tick)
			car.TurnPlanner.update(car, false)
		var next: Vector3 = car._next_waypoint
		seen += Vector2i(1, int(next == Vector3.INF or Vector2(next.x + 450.0, next.z + 475.0).length() < 1.0))
	car.free()
	_props.pop_back()
	return seen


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
	var planned: bool = car._next_waypoint != Vector3.INF
	if run["ticks"] < 0:
		if not planned:
			return
		if _side(run, car._next_waypoint) != run["want"]:
			car._next_crossing = Vector3.INF
			return
	run["ticks"] += 1
	if run["ticks"] < SETTLE_TICKS:
		return
	var signals := lights(car)
	if signals.blink == run["want"] and run["warned"] == 0.0:
		run["warned"] = car.global_position.distance_to(run["crossing"])
	run["wrong"] = run["wrong"] or (signals.blink != NONE and signals.blink != run["want"])
	run["frozen"] = run["frozen"] or car.freeze
	run["glow"] = run["glow"].max(Vector2(signals._left.emission_energy_multiplier,
		signals._right.emission_energy_multiplier))
	var heading: Vector3 = run["way"].inverse() * -car.global_basis.z
	run["turned"] = atan2(-heading.x, -heading.z)  # positivo, a la izquierda
	var to: Vector3 = car._target_waypoint - car.global_position
	to.y = 0.0  # la losa está en alto y el destino, en la calle
	# Recto otra vez: ya sigue el destino nuevo y la direccional se apagó sola.
	run["done"] = not planned and to.length() > 40.0 \
		and signals.blink == NONE and to.normalized().dot(-car.global_basis.z) > 0.97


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
