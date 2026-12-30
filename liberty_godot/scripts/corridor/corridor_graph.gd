extends RefCounted
## Convierte la tabla de vialidades de CorridorMap en un grafo navegable: un
## nodo por cruce o extremo de calle y nodos de paso cada 50 m como mucho en los
## tramos largos (la carretera federal mide 5,4 km sin un solo cruce).

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")

const ROAD_Y := 0.5
## Separación máxima entre nodos vecinos.
const STEP := 50.0
## Las claves de arista son `desde * STRIDE + hasta`: caben 100 000 nodos.
const STRIDE := 100000

## Salidas de cada nodo: un cruce real tiene tres o más.
static var exits := PackedByteArray()
static var speeds: Dictionary = {}
static var _ids: Dictionary = {}


## Llena un grafo vacío con todas las vialidades del corredor.
static func fill(astar: AStar3D) -> void:
	exits.clear()
	speeds.clear()
	_ids.clear()
	for road in CorridorMap.ROADS:
		_trace(astar, road)


static func edge_key(from_id: int, to_id: int) -> int:
	return from_id * STRIDE + to_id


static func _trace(astar: AStar3D, road: Array) -> void:
	var speed: float = CorridorMap.SPEED[road[4]]
	var stops := _stops(road)
	var last := _node(astar, road, stops[0])
	for i in range(1, stops.size()):
		var length := stops[i] - stops[i - 1]
		var pieces := maxi(ceili(length / STEP - 0.01), 1)
		for piece in range(1, pieces + 1):
			var here := stops[i - 1] + length * float(piece) / float(pieces)
			var id := _node(astar, road, here)
			_join(astar, last, id, speed)
			last = id


## Extremos de la calle y cada vialidad perpendicular que la toca, en orden.
static func _stops(road: Array) -> PackedFloat32Array:
	var stops := PackedFloat32Array([road[2], road[3]])
	for other in CorridorMap.ROADS:
		if other[0] == road[0]:
			continue
		var crosses: bool = other[1] > road[2] + 0.5 and other[1] < road[3] - 0.5
		if crosses and road[1] > other[2] - 0.5 and road[1] < other[3] + 0.5:
			stops.append(other[1])
	stops.sort()
	return stops


static func _node(astar: AStar3D, road: Array, along: float) -> int:
	var point := Vector3(road[1], ROAD_Y, along)
	if road[0] == CorridorMap.EW:
		point = Vector3(along, ROAD_Y, road[1])
	var key := Vector2i(roundi(point.x), roundi(point.z))
	if _ids.has(key):
		return _ids[key]
	var id := astar.get_point_count()
	_ids[key] = id
	astar.add_point(id, point)
	exits.append(0)
	return id


static func _join(astar: AStar3D, from_id: int, to_id: int, speed: float) -> void:
	if from_id == to_id or speeds.has(edge_key(from_id, to_id)):
		return
	astar.connect_points(from_id, to_id)
	exits[from_id] += 1
	exits[to_id] += 1
	speeds[edge_key(from_id, to_id)] = speed
	speeds[edge_key(to_id, from_id)] = speed
