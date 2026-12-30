extends RefCounted
## Trazo de la vialidad deducido de `CorridorMap.ROADS`: cruceros, tramos libres entre
## cruceros y resta de rectángulos. Solo cálculo, no dibuja nada.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")

## Tramo sin rayas pegado al crucero: ahí caben el cruce peatonal y la línea de alto.
const APRON := 6.5
## Embudo de la carretera al entrar a la ciudad.
const TAPER := 60.0
enum End { OPEN, JUNCTION, PLAIN, TAPER }

## Glorieta de la Puerta de Chihuahua: orilla exterior del anillo e isla central.
const RING := Rect2(-60.5, 4989.5, 121.0, 121.0)
const ISLAND := Rect2(-49.5, 5000.5, 99.0, 99.0)
## Las dos manzanas que rodean la glorieta, medidas a la guarnición.
const PLAZA := Rect2(-94.5, 4855.5, 189.0, 339.0)
const ISLAND_RADIUS := 24.0
## Plazoleta de cobro y explanada del parador: piso de asfalto en vez de desierto.
const TOLL_PAD := Rect2(-20.0, 1950.0, 40.0, 100.0)
const TOLL_TAPER := 50.0
const STOP_PAD := Rect2(20.0, 520.0, 130.0, 160.0)
const STOP_ACCESS: Array[Rect2] = [Rect2(12.5, 528.0, 7.5, 18.0), Rect2(12.5, 654.0, 7.5, 18.0)]
## Suelo que pone `water_forge`: el vaso de El Rejón con su orilla y el canal.
const LAKE := Rect2(-750.0, 4640.0, 270.0, 620.0)
## Hasta dónde llega el desierto plano junto a la carretera antes de las dunas.
const FLAT_SIDE := 40.0
const BERM := 700.0
const SAND_TINT := Color(0.88, 0.87, 0.84)


## Cruceros que tocan el área: { rect, ns, ew, legs } con los brazos en bits N S W E.
static func junctions(area: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n: int in Map.ROADS.size():
		if Map.ROADS[n][0] != Map.NS or Map.ROADS[n][5] == "Glorieta":
			continue
		for e: int in Map.ROADS.size():
			if Map.ROADS[e][0] != Map.EW or Map.ROADS[e][5] == "Glorieta" or not meets(Map.ROADS[n], Map.ROADS[e]):
				continue
			var rect := cross_rect(Map.ROADS[n], Map.ROADS[e])
			if rect.intersects(area):
				out.append({"rect": rect, "ns": n, "ew": e, "legs": _legs(Map.ROADS[n], Map.ROADS[e])})
	return out


static func meets(a: Array, b: Array) -> bool:
	return b[1] >= a[2] - 0.1 and b[1] <= a[3] + 0.1 and a[1] >= b[2] - 0.1 and a[1] <= b[3] + 0.1


static func cross_rect(ns: Array, ew: Array) -> Rect2:
	var hx: float = Map.HALF[ns[4]]
	var hz: float = Map.HALF[ew[4]]
	return Rect2(ns[1] - hx, ew[1] - hz, hx * 2.0, hz * 2.0)


static func _legs(ns: Array, ew: Array) -> int:
	var bits := 0
	bits |= Blocks.N if ns[2] < ew[1] - 1.0 else 0
	bits |= Blocks.S if ns[3] > ew[1] + 1.0 else 0
	bits |= Blocks.W if ew[2] < ns[1] - 1.0 else 0
	bits |= Blocks.E if ew[3] > ns[1] + 1.0 else 0
	return bits


## Tramos de una vialidad entre cruceros: [desde, hasta, remate inicial, remate final].
static func spans(index: int) -> Array[PackedFloat32Array]:
	var road: Array = Map.ROADS[index]
	var cuts: Array[Vector2] = []
	for other: Array in Map.ROADS:
		if other[0] != road[0] and meets(road, other):
			cuts.append(Vector2(other[1] - Map.HALF[other[4]], other[1] + Map.HALF[other[4]]))
	cuts.sort()
	var out: Array[PackedFloat32Array] = []
	var cursor: float = road[2]
	var kind := _end_kind(road, road[2])
	for cut: Vector2 in cuts:
		if cut.x > cursor + 0.01:
			out.append(PackedFloat32Array([cursor, cut.x, kind, End.JUNCTION]))
		cursor = maxf(cursor, cut.y)
		kind = End.JUNCTION
	if cursor < road[3] - 0.01:
		out.append(PackedFloat32Array([cursor, road[3], kind, _end_kind(road, road[3])]))
	return out


## Parte del tramo que lleva rayas: descuenta el paso peatonal de cada crucero.
static func body(span: PackedFloat32Array) -> Vector2:
	var room := minf(APRON, (span[1] - span[0]) * 0.4)
	return Vector2(span[0] + (room if span[2] == End.JUNCTION else 0.0),
		span[1] - (room if span[3] == End.JUNCTION else 0.0))


## Vialidades con calzadas separadas por camellón o barrera.
static func is_split(road_class: int) -> bool:
	return road_class in [Map.Road.AVENIDA, Map.Road.CARRETERA, Map.Road.INTERESTATAL]


static func _end_kind(road: Array, at: float) -> int:
	if road[4] == Map.Road.CARRETERA:
		return End.TAPER
	if road[4] == Map.Road.PUENTE:
		return End.OPEN
	for other: Array in Map.ROADS:
		if other[4] == Map.Road.PUENTE and other[1] == road[1] and (other[2] == at or other[3] == at):
			return End.PLAIN
	return End.OPEN


## Franja de una vialidad: `a` y `b` a lo ancho desde el eje, `from` y `to` a lo largo.
static func strip(road: Array, a: float, b: float, from: float, to: float) -> Rect2:
	if road[0] == Map.NS:
		return Rect2(road[1] + a, from, b - a, to - from)
	return Rect2(from, road[1] + a, to - from, b - a)


## Suelo con relieve que dibuja `terrain_forge`: berma de los bordes y dunas.
static func wild(area: Rect2) -> Array[Rect2]:
	var long := Map.Z_CHIHUAHUA - Map.Z_JUAREZ
	var bands: Array[Rect2] = [
		Rect2(-Map.X_LIMIT, area.position.y, Map.X_LIMIT - BERM, area.size.y),
		Rect2(BERM, area.position.y, Map.X_LIMIT - BERM, area.size.y),
		Rect2(-BERM, Map.Z_JUAREZ, BERM - FLAT_SIDE, long),
		Rect2(FLAT_SIDE, Map.Z_JUAREZ, BERM - FLAT_SIDE, long),
	]
	var holes: Array[Rect2] = [LAKE, Map.CHANNEL, STOP_PAD]
	return subtract(clipped(bands, area), holes)


static func clipped(rects: Array[Rect2], area: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2 in rects:
		var c := r.intersection(area)
		if c.has_area():
			out.append(c)
	return out


## Rectángulos que quedan de `from` al quitarle los de `holes`, sin encimarse.
static func subtract(from: Array[Rect2], holes: Array[Rect2]) -> Array[Rect2]:
	var rest := from
	for hole: Rect2 in holes:
		var next: Array[Rect2] = []
		for r: Rect2 in rest:
			_cut(r, hole, next)
		rest = next
	return rest


static func _cut(r: Rect2, hole: Rect2, out: Array[Rect2]) -> void:
	var c := r.intersection(hole)
	if c.size.x < 0.001 or c.size.y < 0.001:
		out.append(r)
		return
	var pieces: Array[Rect2] = [
		Rect2(r.position.x, r.position.y, r.size.x, c.position.y - r.position.y),
		Rect2(r.position.x, c.end.y, r.size.x, r.end.y - c.end.y),
		Rect2(r.position.x, c.position.y, c.position.x - r.position.x, c.size.y),
		Rect2(c.end.x, c.position.y, r.end.x - c.end.x, c.size.y),
	]
	for piece: Rect2 in pieces:
		if piece.size.x > 0.001 and piece.size.y > 0.001:
			out.append(piece)


## Rectángulos que cubren un contorno de lados rectos: el contorno completo si ya es
## un rectángulo, o sus franjas horizontales si hace esquinas hacia dentro.
static func solid_rects(corners: PackedVector2Array) -> Array[Rect2]:
	var box := Rect2(corners[0], Vector2.ZERO)
	var levels: Array[float] = []
	for p: Vector2 in corners:
		box = box.expand(p)
		if not levels.has(p.y):
			levels.append(p.y)
	if corners.size() <= 4:
		return [box]
	levels.sort()
	var out: Array[Rect2] = []
	for i: int in levels.size() - 1:
		var mid := (levels[i] + levels[i + 1]) * 0.5
		var hits: Array[float] = []
		for k: int in corners.size():
			var a := corners[k]
			var b := corners[(k + 1) % corners.size()]
			if (a.y > mid) != (b.y > mid):
				hits.append(a.x)
		hits.sort()
		for k: int in range(0, hits.size() - 1, 2):
			out.append(Rect2(hits[k], levels[i], hits[k + 1] - hits[k], levels[i + 1] - levels[i]))
	return out


## Cajas de 7 flotantes (centro, tamaño, giro) apoyadas en `top` y de `depth` de grueso.
static func push_box(out: PackedFloat32Array, r: Rect2, top: float, depth: float, yaw: float = 0.0) -> void:
	var c := r.get_center()
	out.append_array([c.x, top - depth * 0.5, c.y, r.size.x, depth, r.size.y, yaw])


## Número estable entre 0 y 1 para repartir parches, plantas y desgaste.
static func chance(x: float, z: float) -> float:
	return absf(fmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0))
