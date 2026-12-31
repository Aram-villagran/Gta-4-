extends RefCounted
## Manzanas de las tres ciudades, deducidas de `CorridorMap.ROADS`. Calles y
## lotes leen la misma lista: así la banqueta y la fachada siempre coinciden.
##
## Cada manzana es un `Dictionary`:
##   curb   Rect2 hasta la guarnición (arranque de la banqueta)
##   lot    Rect2 edificable, ya descontada la banqueta
##   sides  bits N(1) S(2) W(4) E(8): lados que dan a una vialidad
##   sector CorridorMap.Sector
##   seed   entero estable por posición
##   reserved  true si la ocupa un monumento (sin edificios genéricos)

const Map := preload("res://scripts/corridor/corridor_map.gd")

const N := 1
const S := 2
const W := 4
const E := 8
## Orilla exterior de cada ciudad: una crujía de lotes detrás de la última calle.
const REGIONS: Array[Rect2] = [
	Rect2(-480.0, 3240.0, 1120.0, 3220.0),
	# Al poniente la presa El Rejón parte en dos la ciudad.
	Rect2(-640.0, 3440.0, 160.0, 1110.0), Rect2(-640.0, 5440.0, 160.0, 1020.0),
	# Al poniente de la aduana la ciudad arranca detrás del malecón.
	Rect2(-480.0, -4652.0, 380.0, 202.0), Rect2(-100.0, -4690.0, 480.0, 240.0), Rect2(-480.0, -4450.0, 860.0, 2010.0),
	# El Paso en cuatro cuartos: cada uno con su propia traza.
	Rect2(-480.0, -6100.0, 280.0, 1220.0), Rect2(-200.0, -6100.0, 860.0, 1220.0),
	Rect2(-480.0, -6960.0, 480.0, 860.0), Rect2(0.0, -6960.0, 660.0, 860.0),
]

static var _all: Array[Dictionary] = []

static func all() -> Array[Dictionary]:
	if _all.is_empty():
		for region: Rect2 in REGIONS:
			_collect(region, _all)
	return _all

## Manzanas cuyo centro cae en la celda: cada una se hornea una sola vez.
static func in_cell(cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for block: Dictionary in all():
		var center: Vector2 = (block["curb"] as Rect2).get_center()
		if Map.cell_at(center.x, center.y) == cell:
			out.append(block)
	return out

static func _collect(region: Rect2, out: Array[Dictionary]) -> void:
	var xs := _lines(region, Map.NS)
	var zs := _lines(region, Map.EW)
	for ix: int in xs.size() - 1:
		for iz: int in zs.size() - 1:
			var block := _block(Rect2(xs[ix], zs[iz], xs[ix + 1] - xs[ix], zs[iz + 1] - zs[iz]))
			if block["sides"] != 0:
				out.append(block)

static func _lines(region: Rect2, axis: int) -> PackedFloat32Array:
	var low := region.position.x if axis == Map.NS else region.position.y
	var high := region.end.x if axis == Map.NS else region.end.y
	var out := PackedFloat32Array([low, high])
	for road: Array in Map.ROADS:
		# El anillo de la glorieta partiría en dos a toda la ciudad.
		if road[0] != axis or road[5] == "Glorieta" or not _touches(road, region):
			continue
		if road[1] > low and road[1] < high and not out.has(road[1]):
			out.append(road[1])
	out.sort()
	return out

static func _touches(road: Array, region: Rect2) -> bool:
	return Map.road_rect(road, 0.0).intersects(region.grow(-20.0))

static func _block(gross: Rect2) -> Dictionary:
	var mid := gross.get_center()
	var roads := [
		_road_on(Map.EW, gross.position.y, mid.x), _road_on(Map.EW, gross.end.y, mid.x),
		_road_on(Map.NS, gross.position.x, mid.y), _road_on(Map.NS, gross.end.x, mid.y),
	]
	var curb := _inset(gross, roads, false)
	var sides := 0
	for i: int in 4:
		sides |= (1 << i) if roads[i] >= 0 else 0
	return {
		"curb": curb, "lot": _inset(gross, roads, true), "sides": sides,
		"sector": Map.sector_at(mid.y), "reserved": _is_reserved(curb),
		"seed": absi(roundi(mid.x) * 73856093 ^ roundi(mid.y) * 19349663),
	}

## Clase de la vialidad que corre por esa línea a la altura dada, o -1.
static func _road_on(axis: int, line: float, along: float) -> int:
	for road: Array in Map.ROADS:
		if road[0] == axis and is_equal_approx(road[1], line) and road[2] <= along and road[3] >= along:
			return road[4]
	return -1

static func _inset(gross: Rect2, roads: Array, with_walk: bool) -> Rect2:
	var cut := [0.0, 0.0, 0.0, 0.0]
	for i: int in 4:
		if roads[i] >= 0:
			cut[i] = Map.HALF[roads[i]] + (Map.WALK[roads[i]] if with_walk else 0.0)
	return gross.grow_individual(-cut[2], -cut[0], -cut[3], -cut[1])

static func _is_reserved(curb: Rect2) -> bool:
	for zone: Rect2 in Map.RESERVED:
		if zone.intersects(curb.grow(-4.0)):
			return true
	return false
