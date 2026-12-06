extends RefCounted
## Grafo navegable del distrito sobre AStar3D: un nodo por cruce y aristas
## bidireccionales entre cruces vecinos, siempre por encima de las calles.
## La persecución policial y los bloqueos sacan sus rutas de aquí.

const CityGrid := preload("res://scripts/world/city_grid.gd")

## Intersecciones que se prueban como entrada y salida de una ruta.
const CANDIDATES := 3
## Un nodo más cerca que esto ya se considera alcanzado.
const ARRIVE_RADIUS := 10.0
## Franja por delante del jugador donde se monta un bloqueo.
const BLOCKADE_MIN := 65.0
const BLOCKADE_MAX := 95.0
const BLOCKADE_IDEAL := 80.0

static var _graph: AStar3D = null


## Grafo construido una sola vez con los cruces de city_grid.gd.
static func graph() -> AStar3D:
	if _graph != null:
		return _graph
	var astar := AStar3D.new()
	var points := CityGrid.crossings()
	for i in points.size():
		astar.add_point(i, points[i])
	_link(astar)
	_graph = astar
	return _graph


static func _link(astar: AStar3D) -> void:
	var columns := CityGrid.streets_x().size()
	var rows := CityGrid.streets_z().size()
	for xi in columns:
		for zi in rows:
			var id := xi * rows + zi
			if xi + 1 < columns:
				astar.connect_points(id, id + rows)
			if zi + 1 < rows:
				astar.connect_points(id, id + 1)


static func crossings() -> Array[Vector3]:
	return CityGrid.crossings()


## Cruce más cercano a un punto, ignorando la altura.
static func nearest_crossing(point: Vector3) -> Vector3:
	return CityGrid.nearest_crossing(point)


## Ruta entre dos posiciones cualesquiera, sin el origen ni el destino: una
## secuencia de cruces desde la entrada hasta la salida del recorrido.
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


## Primer cruce de la ruta que el coche todavía no ha dejado atrás; si ya está
## encima de todos, devuelve el destino para que vaya en línea recta.
static func next_corner(from: Vector3, to: Vector3) -> Vector3:
	for point in route(from, to):
		if point.distance_to(from) > ARRIVE_RADIUS:
			return point
	return to


## Cruce donde interesa cortar el paso: el que cae sobre la calle por la que va
## el jugador, entre 65 y 95 m por delante y lo más cerca posible de 80 m.
static func blockade_point(from: Vector3, forward: Vector3) -> Vector3:
	var direction := Vector3(forward.x, 0.0, forward.z).normalized()
	if direction.length() < 0.1:
		return CityGrid.nearest_crossing(from)
	var best := Vector3.ZERO
	var best_score := INF
	for point in crossings():
		var offset := Vector3(point.x - from.x, 0.0, point.z - from.z)
		var ahead := offset.dot(direction)
		if ahead < BLOCKADE_MIN or ahead > BLOCKADE_MAX:
			continue
		var lateral := (offset - direction * ahead).length()
		var score := lateral * 2.0 + absf(ahead - BLOCKADE_IDEAL)
		if score < best_score:
			best_score = score
			best = point
	if best_score < INF:
		return best
	# Sin cruces en la franja (por ejemplo, cerca del borde): el más cercano a
	# los 80 m por delante.
	return CityGrid.nearest_crossing(from + direction * BLOCKADE_IDEAL)


## Las intersecciones más cercanas a una posición, de la más próxima a la más
## lejana. Probar unas cuantas evita que la ruta arranque hacia atrás cuando el
## coche va a mitad de calle.
static func _nearest(position3: Vector3) -> Array[int]:
	var ids: Array[int] = []
	var astar := graph()
	var reference := Vector3(position3.x, CityGrid.ROAD_Y, position3.z)
	for id in astar.get_point_count():
		ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return astar.get_point_position(a).distance_to(reference) \
			< astar.get_point_position(b).distance_to(reference))
	return ids.slice(0, CANDIDATES)
