extends RefCounted
## Recorrido de un coche por las vialidades del corredor. Guarda el tramo por el
## que va y el siguiente (dos nodos vecinos de RoadGraph cada uno), y de ahí saca
## el punto al que apuntar sobre su carril y la velocidad permitida: vía, curva,
## semáforo, alto, aduana y coche de delante. Lo usan por igual el coche rígido,
## el cinemático y el que solo mueve sim_director.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const CorridorGraph := preload("res://scripts/corridor/corridor_graph.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")

const TURN_SPEED := 6.0
const U_TURN_SPEED := 3.0
## La vuelta en U de una calle sin salida empieza antes del último nodo (m).
const U_TURN_ROOM := 9.0
## Frenada con la que se calculan todos los límites (m/s²).
const BRAKE := 3.0
## Frenada a partir de la cual ya no se respeta una luz recién puesta en rojo.
const BRAKE_HARD := 6.0
const STOP_TIME := 1.5
const BOOTH_TIME := 4.0
const BOOTH_ZONE := 110.0
const BOOTH_SPEED := 4.0
## Hueco libre entre parachoques al parar detrás de otro.
const GAP := 2.5
## A esta distancia lateral de su carril el coche se da por perdido.
const LOST := 14.0
const NONE := -1

## Semáforo que gobierna cada cruce (id de nodo): lo escribe la rejilla de luces.
static var lights: Dictionary = {}

var from := NONE
var to := NONE
var after := NONE
var heading := Vector3.FORWARD
var road_class := 0
var lane := 0
var cruise := 11.0
## Ritmo propio de cada conductor sobre la velocidad de la vía.
var pace := 1.0
var half_length := 2.3
var long := false
## Separación entre centros con el coche de delante y media longitud de este.
var gap := INF
var gap_half := 2.3
## Resultados del último `step`.
var aim := Vector3.ZERO
var limit := 0.0

var _to_point := Vector3.ZERO
var _lane_point := Vector3.ZERO
var _corner := Vector3.ZERO
var _after_heading := Vector3.FORWARD
var _after_speed := 11.0
var _cross_half := 0.0
var _signal: Object = null
var _stop := false
var _booth := INF
var _hold := 0.0
var _rng := RandomNumberGenerator.new()


## Perfil del coche. `seed_value` fija todas sus decisiones de ruta.
func setup(length: float, seed_value: int) -> void:
	half_length = length * 0.5
	long = length > 9.0
	_rng.seed = seed_value
	pace = _rng.randf_range(0.86, 1.0) * (0.85 if long else 1.0)


## Coloca el coche en un tramo dirigido y devuelve el punto del carril que está
## a `progress` metros del nodo de salida.
func place(from_id: int, to_id: int, lane_index: int, progress: float) -> Vector3:
	lane = lane_index
	gap = INF
	_enter(from_id, to_id)
	var start := RoadGraph.graph().get_point_position(from_id)
	return Vector3(start.x, 0.0, start.z) + heading * progress \
		+ right(heading) * CorridorMap.lane_offset(road_class, lane)


## Se engancha al tramo más cercano en el sentido en que ya mira.
func attach(pos: Vector3, facing: Vector3) -> void:
	var astar := RoadGraph.graph()
	var best := INF
	var pair := Vector2i(0, 1)
	for near in RoadGraphIndex.nearest(astar, pos, 4).duplicate():
		var a := _flat(astar.get_point_position(near))
		for other in astar.get_point_connections(near):
			var b := _flat(astar.get_point_position(other))
			var way := (b - a).normalized()
			var line := Geometry3D.get_closest_point_to_segment(_flat(pos), a, b)
			var ahead := way.dot(facing) >= 0.0
			var score := line.distance_to(_flat(pos)) + (1.0 - absf(way.dot(facing))) * 6.0
			if score < best:
				best = score
				pair = Vector2i(near, other) if ahead else Vector2i(other, near)
	lane = 0
	_enter(pair.x, pair.y)
	var offset := (_flat(pos) - _to_point).dot(right(heading))
	for index in CorridorMap.LANES[road_class]:
		var here := absf(CorridorMap.lane_offset(road_class, index) - offset)
		if here < absf(CorridorMap.lane_offset(road_class, lane) - offset):
			lane = index
	_lane_point = _to_point + right(heading) * CorridorMap.lane_offset(road_class, lane)
	_plan()


func ready() -> bool:
	return to != NONE


## Un paso: avanza de tramo si toca y deja `aim` y `limit` al día.
func step(pos: Vector3, speed: float, delta: float) -> void:
	var flat := _flat(pos)
	if absf((flat - _lane_point).dot(right(heading))) > LOST and not turning():
		attach(pos, heading)
	if _passed(flat):
		_enter(to, after)
	aim = _aim_from(flat, clampf(speed * 0.9, 5.0, 24.0))
	limit = _limit_at(flat, speed, delta)


## Avance sin física: el coche va clavado a la línea de su carril.
func glide(pos: Vector3, distance: float) -> Vector3:
	var next := _flat(pos) + heading * distance
	if (_corner - next).dot(heading) <= 0.0:
		var rest := (next - _corner).dot(heading)
		var corner := _corner
		_enter(to, after)
		next = corner + heading * rest
	var side := right(heading)
	next += side * (_lane_point - next).dot(side)
	return Vector3(next.x, pos.y, next.z)


func turning() -> bool:
	return _after_heading.dot(heading) < 0.7


## Punto del cruce que viene y dirección de salida, para los intermitentes.
func to_point() -> Vector3:
	return _to_point


func after_point() -> Vector3:
	return _to_point + _after_heading * 40.0


func lane_point() -> Vector3:
	return _lane_point


static func right(way: Vector3) -> Vector3:
	return Vector3(-way.z, 0.0, way.x)


static func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)


func _enter(from_id: int, to_id: int) -> void:
	from = from_id
	to = to_id
	var astar := RoadGraph.graph()
	_to_point = _flat(astar.get_point_position(to))
	heading = (_to_point - _flat(astar.get_point_position(from))).normalized()
	road_class = _class_between(astar.get_point_position(from), _to_point)
	lane = mini(lane, CorridorMap.LANES[road_class] - 1)
	cruise = CorridorMap.SPEED[road_class] * pace
	_lane_point = _to_point + right(heading) * CorridorMap.lane_offset(road_class, lane)
	_hold = 0.0
	_plan()


## Elige el tramo siguiente: casi siempre de frente, a la derecha desde el carril
## exterior y a la izquierda desde el interior.
func _plan() -> void:
	var astar := RoadGraph.graph()
	var total := 0.0
	after = from
	for id in astar.get_point_connections(to):
		if id == from:
			continue
		var weight := _weight(id, (_flat(astar.get_point_position(id)) - _to_point).normalized())
		total += weight
		if _rng.randf() * total < weight:
			after = id
	var end := _flat(astar.get_point_position(after))
	_after_heading = (end - _to_point).normalized()
	var next_class := _class_between(_to_point, end)
	var next_lane := mini(lane, CorridorMap.LANES[next_class] - 1)
	_after_speed = CorridorMap.SPEED[next_class] * pace
	_corner = _to_point + right(_after_heading) * CorridorMap.lane_offset(next_class, next_lane)
	if after == from:
		_corner = _lane_point - heading * U_TURN_ROOM
		_after_speed = U_TURN_SPEED
	elif turning():
		_corner += right(heading) * CorridorMap.lane_offset(road_class, lane)
		_after_speed = TURN_SPEED
	_read_crossing()


func _weight(id: int, way: Vector3) -> float:
	var weight := 6.0
	if way.dot(heading) < 0.7:
		var to_right := way.dot(right(heading)) > 0.0
		var last: int = CorridorMap.LANES[road_class] - 1
		weight = 1.0 if (lane == last if to_right else lane == 0) and not long else 0.001
	return weight * (0.02 if CorridorGraph.exits[id] < 2 else 1.0)


## Qué obliga a parar en el nodo que viene: semáforo, alto o caseta de aduana.
func _read_crossing() -> void:
	_cross_half = 0.0
	var along := CorridorMap.NS if absf(heading.z) > 0.5 else CorridorMap.EW
	for road in CorridorMap.ROADS:
		if road[0] != along and _on_road(road, _to_point):
			_cross_half = maxf(_cross_half, CorridorMap.HALF[road[4]])
	var junction: bool = CorridorGraph.exits[to] >= RoadGraph.JUNCTION_EXITS
	_signal = lights.get(to) if junction else null
	_stop = junction and road_class == CorridorMap.Road.CALLE
	_booth = INF
	if along == CorridorMap.NS and absf(_to_point.x) < 250.0:
		var site := &"aduana_cbp" if heading.z < 0.0 else &"aduana_mexico"
		var z: float = CorridorMap.SITES[site][0].z
		if (z - _to_point.z) * heading.z < BOOTH_ZONE and _is_crossing_lane():
			_booth = z


## Los dos puentes y las calles que llegan a ellos están en x = 0 y x = 200.
func _is_crossing_lane() -> bool:
	return absf(_to_point.x) < 1.0 or absf(_to_point.x - CorridorMap.SITES[&"puente_cordova"][0].x) < 1.0


func _passed(flat: Vector3) -> bool:
	var left := (_corner - flat).dot(heading)
	return left <= 0.4 or (turning() and left < 8.0 and (flat - _corner).dot(_after_heading) > 2.0)


func _aim_from(flat: Vector3, reach: float) -> Vector3:
	var side := right(heading)
	var left := (_corner - flat).dot(heading)
	if reach > left:
		return _corner + _after_heading * (reach - left)
	return flat + heading * reach + side * (_lane_point - flat).dot(side)


func _limit_at(flat: Vector3, speed: float, delta: float) -> float:
	var left := maxf((_corner - flat).dot(heading), 0.0)
	var top := cruise
	if _after_speed < cruise:
		top = minf(top, sqrt(_after_speed * _after_speed + 2.0 * BRAKE * maxf(left - 3.0, 0.0)))
	if gap < 80.0:
		top = minf(top, sqrt(2.0 * BRAKE * maxf(gap - half_length - gap_half - GAP, 0.0)))
	var line := (_to_point - flat).dot(heading) - _cross_half - half_length - 1.5
	if is_instance_valid(_signal):
		if line > -1.0 and speed * speed < 2.0 * BRAKE_HARD * maxf(line, 1.0) \
				and _signal.is_red_for(heading):
			top = minf(top, _brake_to(line))
	elif _stop and _hold < STOP_TIME:
		top = minf(top, _halt(line, speed, delta))
	if _booth != INF:
		var booth := (_booth - flat.z) * heading.z
		if booth > -5.0 and booth < BOOTH_ZONE:
			top = minf(top, sqrt(BOOTH_SPEED * BOOTH_SPEED + 2.0 * BRAKE * maxf(booth - 80.0, 0.0)))
			if _hold < BOOTH_TIME and booth > -1.0:
				top = minf(top, _halt(booth, speed, delta))
	return top


## Frena hasta la línea y cuenta el tiempo parado en ella.
func _halt(line: float, speed: float, delta: float) -> float:
	if line < -2.0:
		return INF
	if line < 2.5 and speed < 0.6:
		_hold += delta
	return _brake_to(line)


static func _brake_to(line: float) -> float:
	return sqrt(2.0 * BRAKE * line) if line > 0.4 else 0.0


static func _on_road(road: Array, point: Vector3) -> bool:
	var along := point.z if road[0] == CorridorMap.NS else point.x
	var across := point.x if road[0] == CorridorMap.NS else point.z
	return absf(across - road[1]) < 0.6 and along > road[2] - 0.6 and along < road[3] + 0.6


static func _class_between(a: Vector3, b: Vector3) -> int:
	var middle := (a + b) * 0.5
	var axis := CorridorMap.NS if absf(b.z - a.z) > absf(b.x - a.x) else CorridorMap.EW
	for road in CorridorMap.ROADS:
		if road[0] == axis and _on_road(road, middle):
			return road[4]
	return CorridorMap.Road.CALLE
