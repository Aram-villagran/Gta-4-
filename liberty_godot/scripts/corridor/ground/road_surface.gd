extends RefCounted
## Rodamiento: carriles con rayas del shader, cruceros limpios, embudos y la
## superficie de la glorieta. Todo a y = 0 y recortado a la celda.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Outline := preload("res://scripts/corridor/ground/outline.gd")

const ASPHALT := Color(0.80, 0.80, 0.82)
const DIRT := Color(0.86, 0.78, 0.68)
## Realce del lomo de tierra en el camellón de la carretera.
const MOUND := 0.14


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	forge.ambient(1.0, 1.0)
	for crossing: Dictionary in Layout.junctions(area):
		plain(forge, (crossing["rect"] as Rect2).intersection(area))
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		if road[5] == "Glorieta" or not Map.road_rect(road).intersects(area):
			continue
		for span: PackedFloat32Array in Layout.spans(i):
			if Layout.strip(road, -Map.HALF[road[4]], Map.HALF[road[4]], span[0], span[1]).intersects(area):
				_span(forge, area, road, span, lod)
	_ring(forge, area)
	_pads(forge, area)


## Piso horizontal que mira hacia arriba, con la pintura vigente.
static func floor_quad(forge: Forge, r: Rect2, y: float = 0.0) -> void:
	if r.size.x < 0.001 or r.size.y < 0.001:
		return
	forge.quad(Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y),
		Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))


static func plain(forge: Forge, r: Rect2) -> void:
	forge.paint(Forge.Layer.ASPHALT, ASPHALT)
	floor_quad(forge, r)


## Franja con rayas. `center` es el eje de la calzada y `flip` lleva +x de la UV hacia
## la orilla: así la raya amarilla siempre cae del lado del camellón.
static func lanes(forge: Forge, r: Rect2, axis: int, center: float, flip: float, count: int, kind: int) -> void:
	if r.size.x < 0.001 or r.size.y < 0.001:
		return
	forge.paint(Forge.Layer.ASPHALT, ASPHALT, Forge.Mode.ROAD, count, kind)
	var a := r.position
	var b := r.end
	var corners: Array[Vector3] = [Vector3(a.x, 0.0, b.y), Vector3(b.x, 0.0, b.y),
		Vector3(b.x, 0.0, a.y), Vector3(a.x, 0.0, a.y)]
	var uvs: Array[Vector2] = []
	for p: Vector3 in corners:
		uvs.append(Vector2((p.x - center) * flip, p.z) if axis == Map.NS else Vector2((p.z - center) * flip, p.x))
	forge.quad_uv(corners, uvs)


static func _span(forge: Forge, area: Rect2, road: Array, span: PackedFloat32Array, lod: int) -> void:
	var half: float = Map.HALF[road[4]]
	var body := Layout.body(span) if lod == 0 else Vector2(span[0], span[1])
	if road[4] == Map.Road.CARRETERA:
		body = Vector2(span[0] + Layout.TAPER, span[1] - Layout.TAPER)
		_taper(forge, area, road, span[0], 1.0, 6 if lod == 0 else 1)
		_taper(forge, area, road, span[1], -1.0, 6 if lod == 0 else 1)
	elif lod == 0:
		plain(forge, Layout.strip(road, -half, half, span[0], body.x).intersection(area))
		plain(forge, Layout.strip(road, -half, half, body.y, span[1]).intersection(area))
	elif road[4] == Map.Road.AVENIDA:
		# El camellón acaba antes que la calzada: de lejos ese hueco también se tapa.
		var tips := Layout.body(span)
		var m: float = Map.MEDIAN[road[4]]
		plain(forge, Layout.strip(road, -m, m, span[0], tips.x).intersection(area))
		plain(forge, Layout.strip(road, -m, m, tips.y, span[1]).intersection(area))
	_carriageways(forge, area, road, body)


static func _carriageways(forge: Forge, area: Rect2, road: Array, body: Vector2) -> void:
	var kind: int = road[4]
	var half: float = Map.HALF[kind]
	var count: int = Map.LANES[kind]
	if not Layout.is_split(kind):
		lanes(forge, Layout.strip(road, -half, half, body.x, body.y).intersection(area), road[0], road[1], 1.0, count, 1)
		return
	var inner: float = Map.MEDIAN[kind]
	var center := inner + count * Map.LANE_WIDTH * 0.5
	var flag := 3 if kind == Map.Road.INTERESTATAL else 2
	lanes(forge, Layout.strip(road, inner, half, body.x, body.y).intersection(area), road[0],
		road[1] + center, 1.0, count, flag)
	lanes(forge, Layout.strip(road, -half, -inner, body.x, body.y).intersection(area), road[0],
		road[1] - center, -1.0, count, flag)
	if kind == Map.Road.INTERESTATAL:
		plain(forge, Layout.strip(road, -inner, inner, body.x, body.y).intersection(area))
	elif kind == Map.Road.CARRETERA:
		_mound(forge, area, body.x, Layout.TOLL_PAD.position.y)
		_mound(forge, area, Layout.TOLL_PAD.end.y, body.y)


## Camellón de tierra de la carretera: dos aguas muy tendidas, sin guarnición.
static func _mound(forge: Forge, area: Rect2, from: float, to: float) -> void:
	var z0 := maxf(from, area.position.y)
	var z1 := minf(to, area.end.y)
	var m: float = Map.MEDIAN[Map.Road.CARRETERA]
	if z1 <= z0:
		return
	forge.paint(Forge.Layer.DIRT, DIRT, Forge.Mode.TERRAIN)
	if area.has_point(Vector2(-1.0, z0)):
		forge.quad(Vector3(-m, 0.0, z1), Vector3(0.0, MOUND, z1), Vector3(0.0, MOUND, z0), Vector3(-m, 0.0, z0))
	if area.has_point(Vector2(1.0, z0)):
		forge.quad(Vector3(0.0, MOUND, z1), Vector3(m, 0.0, z1), Vector3(m, 0.0, z0), Vector3(0.0, MOUND, z0))


## Embudo entre la sección de carretera y la avenida. `inward` apunta a la carretera.
static func _taper(forge: Forge, area: Rect2, road: Array, at: float, inward: float, steps: int) -> void:
	var wide := Vector2(Map.MEDIAN[road[4]], Map.HALF[road[4]])
	var narrow := Vector2(Map.MEDIAN[Map.Road.AVENIDA], Map.HALF[Map.Road.AVENIDA])
	for i: int in steps:
		var t := Vector2(i, i + 1) / steps
		if inward < 0.0:
			t = Vector2(t.y, t.x)
		var north := narrow.lerp(wide, t.x)
		var south := narrow.lerp(wide, t.y)
		var z0 := at + inward * Layout.TAPER * t.x
		var z1 := at + inward * Layout.TAPER * t.y
		for side: float in [-1.0, 1.0]:
			if area.has_point(Vector2(side, (z0 + z1) * 0.5)):
				_taper_side(forge, side, north, south, z0, z1)


static func _taper_side(forge: Forge, side: float, north: Vector2, south: Vector2, z0: float, z1: float) -> void:
	var lane_half := Map.LANE_WIDTH * Map.LANES[Map.Road.AVENIDA] * 0.5
	var edge: float = Map.HALF[Map.Road.CARRETERA]
	forge.paint(Forge.Layer.ASPHALT, ASPHALT, Forge.Mode.ROAD, 2, 2)
	_trapeze(forge, side, Vector2(north.x, north.y), Vector2(south.x, south.y), z0, z1, lane_half)
	forge.paint(Forge.Layer.SAND, Layout.SAND_TINT, Forge.Mode.TERRAIN)
	_trapeze(forge, side, Vector2(north.y, edge), Vector2(south.y, edge), z0, z1, lane_half)
	forge.paint(Forge.Layer.DIRT, DIRT, Forge.Mode.TERRAIN)
	_trapeze(forge, side, Vector2(0.0, north.x), Vector2(0.0, south.x), z0, z1, lane_half)


## Cuadro entre dos anchos (de la orilla interior a la exterior) en z0 y z1.
static func _trapeze(forge: Forge, side: float, north: Vector2, south: Vector2, z0: float, z1: float,
		lane_half: float) -> void:
	var corners: Array[Vector3] = [Vector3(side * south.x, 0.0, z1), Vector3(side * south.y, 0.0, z1),
		Vector3(side * north.y, 0.0, z0), Vector3(side * north.x, 0.0, z0)]
	var uvs: Array[Vector2] = [Vector2(-lane_half, z1), Vector2(south.y - south.x - lane_half, z1),
		Vector2(north.y - north.x - lane_half, z0), Vector2(-lane_half, z0)]
	if side < 0.0:
		corners = [corners[1], corners[0], corners[3], corners[2]]
		uvs = [uvs[1], uvs[0], uvs[3], uvs[2]]
	forge.quad_uv(corners, uvs)


## Anillo de la glorieta: asfalto entre la orilla y la isla.
static func _ring(forge: Forge, area: Rect2) -> void:
	if not Layout.RING.intersects(area):
		return
	var rects := Layout.subtract([Layout.RING] as Array[Rect2], [Layout.ISLAND] as Array[Rect2])
	for r: Rect2 in Layout.clipped(rects, area):
		plain(forge, r)


## Plazoleta de cobro, explanada del parador y sus accesos.
static func _pads(forge: Forge, area: Rect2) -> void:
	var rects: Array[Rect2] = [Layout.TOLL_PAD, Layout.STOP_PAD]
	rects.append_array(Layout.STOP_ACCESS)
	var half: float = Map.HALF[Map.Road.CARRETERA]
	var m: float = Map.MEDIAN[Map.Road.CARRETERA]
	var pad := Layout.TOLL_PAD
	var through: Array[Rect2] = [Rect2(-half, pad.position.y, half - m, pad.size.y), Rect2(m, pad.position.y, half - m, pad.size.y)]
	for r: Rect2 in Layout.subtract(Layout.clipped(rects, area), through):
		plain(forge, r)
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			_toll_wedge(forge, area, side, end)


## Ensanche en diagonal de la plazoleta y el triángulo de desierto que sobra.
static func _toll_wedge(forge: Forge, area: Rect2, side: float, end: float) -> void:
	var near := Vector2(side * 20.0, Layout.TOLL_PAD.get_center().y + end * 50.0)
	var tip := Vector2(side * Map.HALF[Map.Road.CARRETERA], near.y + end * Layout.TOLL_TAPER)
	if not area.has_point((near + tip) * 0.5):
		return
	forge.paint(Forge.Layer.ASPHALT, ASPHALT)
	forge.polygon(PackedVector2Array([Vector2(tip.x, near.y), near, tip]), 0.0)
	forge.paint(Forge.Layer.SAND, Layout.SAND_TINT, Forge.Mode.TERRAIN)
	forge.polygon(PackedVector2Array([near, Vector2(near.x, tip.y), tip]), 0.0)
