extends RefCounted
## Grafo navegable de toda la ciudad sobre AStar3D: un nodo por cruce de la
## cuadrícula de city_config.gd y dos aristas dirigidas entre cruces vecinos,
## cada una con su velocidad permitida. La persecución policial, los bloqueos y
## el tráfico sacan sus rutas de aquí.

const CityConfig := preload("res://scripts/world/city_config.gd")

## Intersecciones que se prueban como entrada y salida de una ruta.
const CANDIDATES := 3
## Un nodo más cerca que esto ya se considera alcanzado.
const ARRIVE_RADIUS := 10.0
## Franja por delante del jugador donde se monta un bloqueo.
const BLOCKADE_MIN := 65.0
const BLOCKADE_MAX := 95.0
const BLOCKADE_IDEAL := 80.0
## Velocidad permitida (m/s) en cada sentido de las calles. Las avenidas
## este-oeste van más rápidas que las travesías norte-sur.
const SPEED_EAST_WEST := 16.0
const SPEED_NORTH_SOUTH := 11.0

## Índices de todas las calles: una más que manzanas por cada eje.
const STREET_X_MIN := CityConfig.COLS_MIN
const STREET_X_MAX := CityConfig.COLS_MAX + 1
const STREET_Z_MIN := CityConfig.ROWS_MIN
const STREET_Z_MAX := CityConfig.ROWS_MAX + 1
const STREET_COLUMNS := STREET_X_MAX - STREET_X_MIN + 1
const STREET_ROWS := STREET_Z_MAX - STREET_Z_MIN + 1
const POINT_COUNT := STREET_COLUMNS * STREET_ROWS

static var _graph: AStar3D = null
static var _points: Array[Vector3] = []
static var _speeds: Dictionary = {}


## Grafo construido una sola vez con todos los cruces de la ciudad.
static func graph() -> AStar3D:
	if _graph != null:
		return _graph
	var astar := AStar3D.new()
	_points.clear()
	for xi in range(STREET_X_MIN, STREET_X_MAX + 1):
		for zi in range(STREET_Z_MIN, STREET_Z_MAX + 1):
			var id := _id(xi, zi)
			var point := Vector3(
				CityConfig.STREET_X0 + float(xi) * CityConfig.PITCH,
				CityConfig.ROAD_Y,
				CityConfig.STREET_Z0 + float(zi) * CityConfig.PITCH)
			astar.add_point(id, point)
			_points.append(point)
	_link(astar)
	_graph = astar
	return _graph


## Aristas de un solo sentido en ambos sentidos: la velocidad puede diferir en
## el futuro sin cambiar el grafo.
static func _link(astar: AStar3D) -> void:
	_speeds.clear()
	for xi in range(STREET_X_MIN, STREET_X_MAX + 1):
		for zi in range(STREET_Z_MIN, STREET_Z_MAX + 1):
			var id := _id(xi, zi)
			if xi < STREET_X_MAX:
				_connect(astar, id, _id(xi + 1, zi), SPEED_EAST_WEST)
			if zi < STREET_Z_MAX:
				_connect(astar, id, _id(xi, zi + 1), SPEED_NORTH_SOUTH)


static func _connect(astar: AStar3D, from_id: int, to_id: int, speed: float) -> void:
	# La lámina del puerto no tiene colisión: una calle que la cruce hundiría a
	# los coches, así que esa arista no existe y las rutas la rodean.
	if _over_water(_points[from_id], _points[to_id]):
		return
	astar.connect_points(from_id, to_id, false)
	astar.connect_points(to_id, from_id, false)
	_speeds[_edge_key(from_id, to_id)] = speed
	_speeds[_edge_key(to_id, from_id)] = speed


## ¿El segmento entre dos cruces toca la bahía (x 330..470, |z| <= 110)? Las
## calles van alineadas con los ejes, así que comparar la caja que envuelve
## ambos puntos con el rectángulo del agua basta para descartar el tramo.
static func _over_water(a: Vector3, b: Vector3) -> bool:
	var min_x := minf(a.x, b.x)
	var max_x := maxf(a.x, b.x)
	var min_z := minf(a.z, b.z)
	var max_z := maxf(a.z, b.z)
	return max_x >= CityConfig.HARBOR_WATER_X and min_x <= CityConfig.HARBOR_MAX_X \
		and max_z >= -CityConfig.HARBOR_HALF_Z and min_z <= CityConfig.HARBOR_HALF_Z


static func _id(xi: int, zi: int) -> int:
	return (xi - STREET_X_MIN) * STREET_ROWS + (zi - STREET_Z_MIN)


static func _edge_key(from_id: int, to_id: int) -> int:
	return from_id * POINT_COUNT + to_id


## ¿El nodo es una salida válida? Ni cae en la bahía ni quedó aislado al
## descartar las aristas que la cruzan.
static func _usable(astar: AStar3D, id: int) -> bool:
	if astar.get_point_connections(id).is_empty():
		return false
	return not CityConfig.over_water(astar.get_point_position(id), 1.0)


## Id del cruce seco con conexiones más cercano a una posición.
static func _nearest_dry_id(position3: Vector3) -> int:
	var astar := graph()
	var reference := Vector3(position3.x, CityConfig.ROAD_Y, position3.z)
	var best_id := -1
	var best_dist := INF
	for id in astar.get_point_count():
		if not _usable(astar, id):
			continue
		var dist := astar.get_point_position(id).distance_to(reference)
		if dist < best_dist:
			best_dist = dist
			best_id = id
	return best_id


## Nodo de la ciudad más cercano a un punto, limitado a los bordes. Si el
## redondeo cae en agua o en un nodo aislado, prueba la vecindad y, si hace
## falta, recorre todo el grafo.
static func _nearest_id(position3: Vector3) -> int:
	var astar := graph()
	var xi := clampi(roundi((position3.x - CityConfig.STREET_X0) / CityConfig.PITCH),
		STREET_X_MIN, STREET_X_MAX)
	var zi := clampi(roundi((position3.z - CityConfig.STREET_Z0) / CityConfig.PITCH),
		STREET_Z_MIN, STREET_Z_MAX)
	var rounded := _id(xi, zi)
	if _usable(astar, rounded):
		return rounded
	var reference := Vector3(position3.x, CityConfig.ROAD_Y, position3.z)
	var best_id := -1
	var best_dist := INF
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var nx := xi + dx
			var nz := zi + dz
			if nx < STREET_X_MIN or nx > STREET_X_MAX \
					or nz < STREET_Z_MIN or nz > STREET_Z_MAX:
				continue
			var candidate := _id(nx, nz)
			if not _usable(astar, candidate):
				continue
			var dist := astar.get_point_position(candidate).distance_to(reference)
			if dist < best_dist:
				best_dist = dist
				best_id = candidate
	if best_id >= 0:
		return best_id
	return _nearest_dry_id(position3)


static func crossings() -> Array[Vector3]:
	var astar := graph()
	var out: Array[Vector3] = []
	for id in astar.get_point_count():
		if _usable(astar, id):
			out.append(astar.get_point_position(id))
	return out


## Cruce seco con conexiones más cercano a un punto, ignorando la altura.
static func nearest_crossing(point: Vector3) -> Vector3:
	var astar := graph()
	var id := _nearest_dry_id(point)
	if id < 0:
		return astar.get_point_position(_id(STREET_X_MIN, STREET_Z_MIN))
	return astar.get_point_position(id)


## Velocidad permitida de la arista dirigida entre los cruces más cercanos a
## cada posición. Devuelve 0 si no hay arista entre ellos.
static func edge_speed(from: Vector3, to: Vector3) -> float:
	graph()
	return float(_speeds.get(_edge_key(_nearest_id(from), _nearest_id(to)), 0.0))


## ¿El punto cae sobre un cruce con la tolerancia dada en cada eje?
static func near_crossing(position3: Vector3, tolerance: float) -> bool:
	var xi := clampi(roundi((position3.x - CityConfig.STREET_X0) / CityConfig.PITCH),
		STREET_X_MIN, STREET_X_MAX)
	var zi := clampi(roundi((position3.z - CityConfig.STREET_Z0) / CityConfig.PITCH),
		STREET_Z_MIN, STREET_Z_MAX)
	var x := CityConfig.STREET_X0 + float(xi) * CityConfig.PITCH
	var z := CityConfig.STREET_Z0 + float(zi) * CityConfig.PITCH
	return absf(position3.x - x) < tolerance and absf(position3.z - z) < tolerance


## Cruce vecino al que apunta un rumbo desde el cruce más cercano. `avoid` es
## el cruce del que se viene: se evita la media vuelta salvo que sea la única
## salida.
static func next_crossing(from: Vector3, heading: Vector3,
		avoid: Vector3 = Vector3.INF) -> Vector3:
	var astar := graph()
	var id := _nearest_id(from)
	if not _usable(astar, id):
		id = _nearest_dry_id(from)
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
		if avoid == Vector3.INF:
			return origin
		return next_crossing(from, heading)
	return astar.get_point_position(best_id)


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
	return nearest_crossing(from + direction * BLOCKADE_IDEAL)


## Las intersecciones más cercanas a una posición, de la más próxima a la más
## lejana. Probar unas cuantas evita que la ruta arranque hacia atrás cuando el
## coche va a mitad de calle.
static func _nearest(position3: Vector3) -> Array[int]:
	var ids: Array[int] = []
	var astar := graph()
	var reference := Vector3(position3.x, CityConfig.ROAD_Y, position3.z)
	for id in astar.get_point_count():
		if _usable(astar, id):
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return astar.get_point_position(a).distance_to(reference) \
			< astar.get_point_position(b).distance_to(reference))
	return ids.slice(0, CANDIDATES)
