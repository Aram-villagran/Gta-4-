extends RefCounted
## Índice espacial de los cruces de RoadGraph. Busca los k cruces usables más
## cercanos mirando solo la vecindad 5x5 de la celda redondeada (25 candidatos
## fijos, sin importar el tamaño de la ciudad) y recorre el grafo entero solo
## si la vecindad no garantiza el mismo resultado que el barrido exacto.

const CityConfig := preload("res://scripts/world/city_config.gd")

const X_MIN := CityConfig.COLS_MIN
const X_MAX := CityConfig.COLS_MAX + 1
const Z_MIN := CityConfig.ROWS_MIN
const Z_MAX := CityConfig.ROWS_MAX + 1
const ROWS := Z_MAX - Z_MIN + 1
## Cualquier cruce fuera de la ventana 5x5 queda a 2,5 pasos o más; con este
## radio, lo encontrado dentro de la ventana es exacto.
const SAFE_RADIUS := 2.0 * CityConfig.PITCH

static var _usable := PackedByteArray()
static var _graph: AStar3D = null
## Búferes reutilizados: la búsqueda no reserva memoria en cada llamada.
static var _ids: Array[int] = []
static var _dists: Array[float] = []
static var _ring: Array[Vector3] = []


## Máscara de cruces usables (con salidas y en seco), calculada una sola vez
## por grafo: el grafo de la ciudad no cambia en partida.
static func _mask(astar: AStar3D) -> void:
	if _graph == astar:
		return
	_usable.resize(astar.get_point_count())
	for id in astar.get_point_count():
		var dry := not CityConfig.over_water(astar.get_point_position(id), 1.0)
		_usable[id] = 1 if dry and not astar.get_point_connections(id).is_empty() else 0
	_graph = astar


## Ids de los `k` cruces usables más cercanos, del más próximo al más lejano.
## Devuelve un búfer compartido: vale hasta la siguiente llamada (duplícalo si
## hay que conservarlo).
static func nearest(astar: AStar3D, position3: Vector3, k: int) -> Array[int]:
	_mask(astar)
	var reference := Vector3(position3.x, CityConfig.ROAD_Y, position3.z)
	var ids := _ids
	var dists := _dists
	ids.clear()
	dists.clear()
	var xi := clampi(roundi((position3.x - CityConfig.STREET_X0) / CityConfig.PITCH), X_MIN, X_MAX)
	var zi := clampi(roundi((position3.z - CityConfig.STREET_Z0) / CityConfig.PITCH), Z_MIN, Z_MAX)
	for nx in range(maxi(xi - 2, X_MIN), mini(xi + 2, X_MAX) + 1):
		for nz in range(maxi(zi - 2, Z_MIN), mini(zi + 2, Z_MAX) + 1):
			_offer(astar, (nx - X_MIN) * ROWS + (nz - Z_MIN), reference, k, ids, dists)
	if ids.size() == k and dists[k - 1] <= SAFE_RADIUS:
		return ids
	ids.clear()
	dists.clear()
	for id in astar.get_point_count():
		_offer(astar, id, reference, k, ids, dists)
	return ids


## Cruces usables a entre `min_r` y `max_r` metros (en planta) de un punto, en
## orden de id como RoadGraph.crossings(). Solo mira las celdas que toca el
## anillo. Devuelve un búfer compartido: vale hasta la siguiente llamada.
static func ring_crossings(astar: AStar3D, center: Vector3, min_r: float,
		max_r: float) -> Array[Vector3]:
	_mask(astar)
	_ring.clear()
	var x := (center.x - CityConfig.STREET_X0) / CityConfig.PITCH
	var z := (center.z - CityConfig.STREET_Z0) / CityConfig.PITCH
	var reach := max_r / CityConfig.PITCH
	for nx in range(maxi(ceili(x - reach), X_MIN), mini(floori(x + reach), X_MAX) + 1):
		for nz in range(maxi(ceili(z - reach), Z_MIN), mini(floori(z + reach), Z_MAX) + 1):
			var id := (nx - X_MIN) * ROWS + (nz - Z_MIN)
			if _usable[id] == 0:
				continue
			var point := astar.get_point_position(id)
			var dist := Vector2(point.x - center.x, point.z - center.z).length()
			if dist >= min_r and dist <= max_r:
				_ring.append(point)
	return _ring


## Inserta un cruce en la lista ordenada si está entre los `k` más cercanos.
## En empate gana el que llegó antes (el de id menor), como el barrido exacto.
static func _offer(astar: AStar3D, id: int, reference: Vector3, k: int,
		ids: Array[int], dists: Array[float]) -> void:
	if _usable[id] == 0:
		return
	var dist := astar.get_point_position(id).distance_to(reference)
	var slot := dists.size()
	while slot > 0 and dists[slot - 1] > dist:
		slot -= 1
	if slot >= k:
		return
	ids.insert(slot, id)
	dists.insert(slot, dist)
	if ids.size() > k:
		ids.resize(k)
		dists.resize(k)
