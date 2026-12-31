extends RefCounted
## Grafo navegable de todo el corredor sobre AStar3D. Los nodos y las aristas
## salen de la tabla de vialidades (corridor_graph.gd) y cada arista guarda su
## velocidad permitida. La persecución policial, los bloqueos y el tráfico sacan
## sus rutas de aquí.

const CorridorGraph := preload("res://scripts/corridor/corridor_graph.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")

## Intersecciones que se prueban como entrada y salida de una ruta.
const CANDIDATES := 3
## Un nodo más cerca que esto ya se considera alcanzado.
const ARRIVE_RADIUS := 10.0
## Franja por delante del jugador donde se monta un bloqueo.
const BLOCKADE_MIN := 65.0
const BLOCKADE_MAX := 95.0
const BLOCKADE_IDEAL := 80.0
## Radio de búsqueda: un cruce a 95 m por delante cabe aunque quede a un lado.
const BLOCKADE_REACH := BLOCKADE_MAX + 25.0
## Velocidad de referencia (m/s) de avenidas y calles.
const SPEED_EAST_WEST := 16.0
const SPEED_NORTH_SOUTH := 11.0
## Salidas a partir de las cuales un nodo es un cruce y no un punto de paso.
const JUNCTION_EXITS := 3

static var _graph: AStar3D = null
## Nodos del grafo: es fijo, así que la lista se calcula una sola vez.
static var _crossings: Array[Vector3] = []


## Grafo construido una sola vez con todas las vialidades del corredor.
static func graph() -> AStar3D:
	if _graph == null:
		var astar := AStar3D.new()
		CorridorGraph.fill(astar)
		_graph = astar
	return _graph


static func _nearest_id(position3: Vector3) -> int:
	return RoadGraphIndex.nearest(graph(), position3, 1)[0]


## Lista compartida de solo lectura: iterarla no asigna memoria.
static func crossings() -> Array[Vector3]:
	if _crossings.is_read_only():
		return _crossings
	var astar := graph()
	for id in astar.get_point_count():
		_crossings.append(astar.get_point_position(id))
	_crossings.make_read_only()
	return _crossings


## Nodo vial más cercano a un punto, ignorando la altura.
static func nearest_crossing(point: Vector3) -> Vector3:
	return graph().get_point_position(_nearest_id(point))


## ¿El nodo más cercano es un cruce de calles? Los puntos de paso de un tramo
## largo y las vueltas sin cruce responden que no: ahí nadie se detiene.
static func is_junction(point: Vector3) -> bool:
	var id := _nearest_id(point)
	return CorridorGraph.exits[id] >= JUNCTION_EXITS


## Velocidad permitida de la arista dirigida entre los nodos más cercanos a
## cada posición. Devuelve 0 si no hay arista entre ellos.
static func edge_speed(from: Vector3, to: Vector3) -> float:
	var from_id := _nearest_id(from)
	var key := CorridorGraph.edge_key(from_id, _nearest_id(to))
	return float(CorridorGraph.speeds.get(key, 0.0))


## ¿El punto cae sobre un cruce de calles con la tolerancia dada en cada eje?
static func near_crossing(position3: Vector3, tolerance: float) -> bool:
	var id := _nearest_id(position3)
	var node := graph().get_point_position(id)
	return CorridorGraph.exits[id] >= JUNCTION_EXITS \
		and absf(position3.x - node.x) < tolerance and absf(position3.z - node.z) < tolerance


## Nodo vecino al que apunta un rumbo desde el nodo más cercano. `avoid` es el
## nodo del que se viene: se evita la media vuelta salvo que sea la única
## salida.
static func next_crossing(from: Vector3, heading: Vector3,
		avoid: Vector3 = Vector3.INF) -> Vector3:
	var astar := graph()
	var id := _nearest_id(from)
	var origin := astar.get_point_position(id)
	var direction := Vector3(heading.x, 0.0, heading.z)
	if direction.length() < 0.01:
		return origin
	direction = direction.normalized()
	var best_id := -1
	var best_score := -INF
	for target in astar.get_point_connections(id):
		var point := astar.get_point_position(target)
		if avoid != Vector3.INF and point.distance_to(avoid) < 0.5:
			continue
		var offset := Vector3(point.x - origin.x, 0.0, point.z - origin.z)
		var score := offset.normalized().dot(direction)
		if score > best_score:
			best_score = score
			best_id = target
	if best_id < 0:
		return origin if avoid == Vector3.INF else next_crossing(from, heading)
	return astar.get_point_position(best_id)


## Ruta entre dos posiciones cualesquiera, sin el origen ni el destino: una
## secuencia de cruces desde la entrada hasta la salida del recorrido.
static func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var astar := graph()
	var points := PackedVector3Array()
	var best_cost := INF
	var best_ids := PackedInt64Array()
	var ends := _nearest(to)
	for start in _nearest(from):
		for end in ends:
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


## Primer cruce de la ruta que el coche todavía no ha dejado atrás, si ya está
## encima de todos, devuelve el destino para que vaya en línea recta.
static func next_corner(from: Vector3, to: Vector3) -> Vector3:
	for point in route(from, to):
		if point.distance_to(from) > ARRIVE_RADIUS:
			return point
	if CityConfig.over_water(to, 1.0):
		return nearest_crossing(to)
	return to


## Cruce donde interesa cortar el paso: el que cae sobre la calle por la que va
## el jugador, entre 65 y 95 m por delante y lo más cerca posible de 80 m.
static func blockade_point(from: Vector3, forward: Vector3) -> Vector3:
	var direction := Vector3(forward.x, 0.0, forward.z).normalized()
	if direction.length() < 0.1:
		return nearest_crossing(from)
	var best := Vector3.ZERO
	var best_score := INF
	for point in RoadGraphIndex.ring_crossings(graph(), from, BLOCKADE_MIN, BLOCKADE_REACH):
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
	return nearest_crossing(from + direction * BLOCKADE_IDEAL)


## Las intersecciones más cercanas a una posición, de la más próxima a la más
## lejana. Probar unas cuantas evita que la ruta arranque hacia atrás cuando el
## coche va a mitad de calle.
static func _nearest(position3: Vector3) -> Array[int]:
	return RoadGraphIndex.nearest(graph(), position3, CANDIDATES).duplicate()
