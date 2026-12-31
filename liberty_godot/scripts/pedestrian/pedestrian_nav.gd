extends RefCounted
## Banquetas del corredor para los peatones: tramos rectos entre bocacalles
## sacados de CorridorMap.ROADS, sitio donde aparecer y siguiente destino.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")

## Tramo mínimo útil y margen antes de la bocacalle.
const SHORTEST := 8.0
const CORNER_GAP := 1.0
const STROLL := Vector2(12.0, 40.0)
const TRIES := 6
## Hasta aquí un peatón que aparece delante de la cámara se nota.
const POP_DISTANCE := 90.0

## Un tramo por elemento: eje, coordenada fija, desde y hasta.
static var _walks: Array[Vector4] = []
## Lado de la calle que ocupa cada tramo: +1 si su coordenada fija es mayor.
static var _sides := PackedFloat32Array()


static func walks() -> Array[Vector4]:
	if _walks.is_empty():
		_index()
	return _walks


## Rumbo (giro en Y) con el que -Z mira a la calzada desde el tramo.
static func street_yaw(index: int) -> float:
	if walks()[index].x == CorridorMap.NS:
		return PI * 0.5 * _sides[index]
	return 0.0 if _sides[index] > 0.0 else PI


static func point_on(walk: Vector4, along: float) -> Vector3:
	if walk.x == CorridorMap.NS:
		return Vector3(walk.y, CorridorMap.CURB, along)
	return Vector3(along, CorridorMap.CURB, walk.y)


## Banqueta al azar entre `near` y `far` metros del foco, fuera de la vista si
## hay cámara. Vector3.INF si no hay ninguna, como en plena carretera.
static func spot_near(focus: Vector3, near: float, far: float, camera: Camera3D) -> Vector3:
	for _i in TRIES:
		var spot := _draw(focus, far)
		if spot == Vector3.INF:
			return spot
		var distance := Vector2(spot.x - focus.x, spot.z - focus.z).length()
		if distance < near or distance > far:
			continue
		if camera == null or distance > POP_DISTANCE \
				or not camera.is_position_in_frustum(spot + Vector3.UP):
			return spot
	return Vector3.INF


## Sorteo por longitud entre los tramos que tocan el cuadro de `reach` metros.
static func _draw(focus: Vector3, reach: float) -> Vector3:
	var total := 0.0
	var picked := Vector3.INF
	for walk in walks():
		var north_south := walk.x == CorridorMap.NS
		var along := focus.z if north_south else focus.x
		if absf(walk.y - (focus.x if north_south else focus.z)) > reach:
			continue
		var start := maxf(walk.z, along - reach)
		var end := minf(walk.w, along + reach)
		if end <= start:
			continue
		total += end - start
		if randf() * total < end - start:
			picked = point_on(walk, randf_range(start, end))
	return picked


## Siguiente destino por la banqueta más cercana, casi siempre hacia delante.
static func pick_target(from: Vector3, heading: Vector3) -> Vector3:
	var best := Vector4.ZERO
	var best_gap := INF
	for walk in walks():
		var north_south := walk.x == CorridorMap.NS
		var along := from.z if north_south else from.x
		var gap := absf(walk.y - (from.x if north_south else from.z)) \
			+ absf(along - clampf(along, walk.z, walk.w))
		if gap < best_gap:
			best_gap = gap
			best = walk
	var axis := best.x == CorridorMap.NS
	var here := from.z if axis else from.x
	var way := heading.z if axis else heading.x
	var sign_: float = signf(way) if absf(way) > 0.1 and randf() < 0.85 else [-1.0, 1.0].pick_random()
	var step := randf_range(STROLL.x, STROLL.y)
	var target := clampf(here + sign_ * step, best.z, best.w)
	if absf(target - here) < 3.0:  # esquina: media vuelta
		target = clampf(here - sign_ * step, best.z, best.w)
	return point_on(best, target)


static func _index() -> void:
	for road in CorridorMap.ROADS:
		var width: float = CorridorMap.WALK[road[4]]
		if width <= 0.0:
			continue
		for side: float in [-1.0, 1.0]:
			_cut(road, road[1] + side * (CorridorMap.HALF[road[4]] + width * 0.5), side)


## Parte la banqueta de un lado en los tramos que dejan libres las calzadas.
static func _cut(road: Array, fixed: float, side: float) -> void:
	var gaps: Array[Vector2] = []
	for other in CorridorMap.ROADS:
		if is_same(other, road):
			continue
		var rect := CorridorMap.road_rect(other, CORNER_GAP)
		var lateral := Vector2(rect.position.x, rect.end.x)
		var span := Vector2(rect.position.y, rect.end.y)
		if road[0] == CorridorMap.EW:
			var swap := lateral
			lateral = span
			span = swap
		if fixed > lateral.x and fixed < lateral.y and span.y > road[2] and span.x < road[3]:
			gaps.append(span)
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var start: float = road[2]
	gaps.append(Vector2(road[3], road[3]))
	for gap in gaps:
		if gap.x - start >= SHORTEST:
			_walks.append(Vector4(road[0], fixed, start, gap.x))
			_sides.append(side)
		start = maxf(start, gap.y)
