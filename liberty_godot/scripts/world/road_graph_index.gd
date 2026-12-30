extends RefCounted
## Índice espacial de los nodos de RoadGraph: casillas de 100 m guardadas en dos
## arreglos planos. Las búsquedas abren casillas alrededor del punto hasta que
## ninguna más lejana puede mejorar el resultado, sin recorrer el corredor.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const CorridorGraph := preload("res://scripts/corridor/corridor_graph.gd")

const BUCKET := 100.0
const COLS := 15
const ROWS := 135

static var _graph: AStar3D = null
## `_start[c].._start[c + 1]` delimita los ids de la casilla `c` en `_items`.
static var _start := PackedInt32Array()
static var _items := PackedInt32Array()
## Búferes reutilizados: la búsqueda no reserva memoria en cada llamada.
static var _ids: Array[int] = []
static var _dists: Array[float] = []
static var _ring: Array[Vector3] = []


static func _col(x: float) -> int:
	return clampi(floori((x + CorridorMap.X_LIMIT) / BUCKET), 0, COLS - 1)


static func _row(z: float) -> int:
	return clampi(floori((z - CorridorMap.Z_NORTH) / BUCKET), 0, ROWS - 1)


## Reparte los nodos en casillas, una sola vez: el grafo no cambia en partida.
static func _sort(astar: AStar3D) -> void:
	if _graph == astar:
		return
	_start.resize(COLS * ROWS + 1)
	_start.fill(0)
	for id in astar.get_point_count():
		var point := astar.get_point_position(id)
		_start[_row(point.z) * COLS + _col(point.x) + 1] += 1
	for cell in COLS * ROWS:
		_start[cell + 1] += _start[cell]
	var next := _start.duplicate()
	_items.resize(astar.get_point_count())
	for id in astar.get_point_count():
		var point := astar.get_point_position(id)
		var cell := _row(point.z) * COLS + _col(point.x)
		_items[next[cell]] = id
		next[cell] += 1
	_graph = astar


## Ids de los `k` nodos más cercanos en planta, del más próximo al más lejano.
## Devuelve un búfer compartido: vale hasta la siguiente llamada (duplícalo si
## hay que conservarlo).
static func nearest(astar: AStar3D, position3: Vector3, k: int) -> Array[int]:
	_sort(astar)
	_ids.clear()
	_dists.clear()
	var reference := Vector3(position3.x, CorridorGraph.ROAD_Y, position3.z)
	var col := _col(position3.x)
	var row := _row(position3.z)
	for ring in ROWS:
		# Todo lo que quede fuera del anillo dista al menos `ring - 1` casillas.
		if _ids.size() == k and _dists[k - 1] <= float(ring - 1) * BUCKET:
			break
		for r in range(maxi(row - ring, 0), mini(row + ring, ROWS - 1) + 1):
			var whole := absi(r - row) == ring
			var step := 1 if whole or ring == 0 else ring * 2
			for c in range(col - ring, col + ring + 1, step):
				if c >= 0 and c < COLS:
					_scan(astar, r * COLS + c, reference, k)
	return _ids


## Nodos a entre `min_r` y `max_r` metros (en planta) de un punto. Solo mira las
## casillas que toca el anillo. Devuelve un búfer compartido: vale hasta la
## siguiente llamada.
static func ring_crossings(astar: AStar3D, center: Vector3, min_r: float,
		max_r: float) -> Array[Vector3]:
	_sort(astar)
	_ring.clear()
	for r in range(_row(center.z - max_r), _row(center.z + max_r) + 1):
		for c in range(_col(center.x - max_r), _col(center.x + max_r) + 1):
			var cell := r * COLS + c
			for i in range(_start[cell], _start[cell + 1]):
				var point := astar.get_point_position(_items[i])
				var dist := Vector2(point.x - center.x, point.z - center.z).length()
				if dist >= min_r and dist <= max_r:
					_ring.append(point)
	return _ring


## Inserta los nodos de una casilla en la lista ordenada de los `k` más cercanos.
static func _scan(astar: AStar3D, cell: int, reference: Vector3, k: int) -> void:
	for i in range(_start[cell], _start[cell + 1]):
		var id := _items[i]
		var dist := astar.get_point_position(id).distance_to(reference)
		var slot := _dists.size()
		while slot > 0 and _dists[slot - 1] > dist:
			slot -= 1
		if slot >= k:
			continue
		_ids.insert(slot, id)
		_dists.insert(slot, dist)
		if _ids.size() > k:
			_ids.resize(k)
			_dists.resize(k)
