extends RefCounted
## Callejero del distrito para la persecución policial: un AStar3D cuyos nodos
## son las intersecciones y cuyas aristas siguen las mismas líneas de calle que
## usa el tráfico. Así la patrulla nunca cruza una manzana de edificios.

const STREET_X: Array[float] = [-100.0, -50.0, 0.0, 50.0, 100.0]
const STREET_Z: Array[float] = [-75.0, -25.0, 25.0, 75.0]
const ROAD_Y := 0.5
## Cuántas intersecciones se prueban como entrada y salida de la ruta.
const CANDIDATES := 3
## Un nodo más cerca que esto ya se considera alcanzado.
const ARRIVE_RADIUS := 10.0

static var _graph: AStar3D = null


## Grafo de intersecciones conectadas en las dos direcciones. Se construye una
## sola vez y se reutiliza en todas las patrullas.
static func graph() -> AStar3D:
	if _graph != null:
		return _graph
	var astar := AStar3D.new()
	for xi in STREET_X.size():
		for zi in STREET_Z.size():
			astar.add_point(_id(xi, zi), Vector3(STREET_X[xi], ROAD_Y, STREET_Z[zi]))
	for xi in STREET_X.size():
		for zi in STREET_Z.size():
			if xi + 1 < STREET_X.size():
				astar.connect_points(_id(xi, zi), _id(xi + 1, zi))
			if zi + 1 < STREET_Z.size():
				astar.connect_points(_id(xi, zi), _id(xi, zi + 1))
	_graph = astar
	return _graph


static func _id(xi: int, zi: int) -> int:
	return xi * STREET_Z.size() + zi


## Ruta por las calles entre dos posiciones cualesquiera, sin el origen ni el
## destino: una secuencia de intersecciones desde la entrada hasta la salida.
static func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var astar := graph()
	var points := PackedVector3Array()
	var best_cost := INF
	var best_ids := PackedInt64Array()
	for start in _nearest(from):
		for end in _nearest(to):
			var ids := astar.get_id_path(start, end)
			if ids.is_empty():
				continue
			var cost := from.distance_to(astar.get_point_position(start)) \
				+ to.distance_to(astar.get_point_position(end))
			for i in range(1, ids.size()):
				cost += astar.get_point_position(ids[i]).distance_to(
					astar.get_point_position(ids[i - 1]))
			if cost < best_cost:
				best_cost = cost
				best_ids = ids
	for id in best_ids:
		points.append(astar.get_point_position(id))
	return points


## Primer punto de la ruta que el coche todavía no ha dejado atrás; si ya está
## encima de todos, devuelve el destino para que vaya en línea recta.
static func next_corner(from: Vector3, to: Vector3) -> Vector3:
	for point in route(from, to):
		if point.distance_to(from) > ARRIVE_RADIUS:
			return point
	return to


## Las intersecciones más cercanas a una posición, de la más próxima a la más
## lejana. Probar unas cuantas evita que la ruta arranque hacia atrás cuando el
## coche va a mitad de calle.
static func _nearest(position3: Vector3) -> Array[int]:
	var ids: Array[int] = []
	var points := graph()
	var total := STREET_X.size() * STREET_Z.size()
	for id in total:
		ids.append(id)
	var reference := Vector3(position3.x, ROAD_Y, position3.z)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return points.get_point_position(a).distance_to(reference) \
			< points.get_point_position(b).distance_to(reference))
	return ids.slice(0, CANDIDATES)
