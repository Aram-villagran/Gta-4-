extends RefCounted
## Lo que sobresale del asfalto: banquetas con rampa, piso interior de las manzanas,
## camellones plantados e isla de la glorieta. Cada figura se recorta a la celda.
##
## Figura: corners, widths y radii de `outline.gd`, más kind, sector y seed.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Outline := preload("res://scripts/corridor/ground/outline.gd")

enum Kind { BLOCK, MEDIAN, ISLAND }
const CURB_PLAIN := Color(0.66, 0.64, 0.60)
const CURB_YELLOW := Color(0.88, 0.63, 0.14)
const WALKS: Array[Color] = [Color(0.95, 0.90, 0.83), Color(0.9, 0.86, 0.8), Color(0.92, 0.87, 0.8), Color(0.95, 0.94, 0.92)]
const PAVED: Array[Color] = [Color(0.84, 0.78, 0.70), Color(0.8, 0.75, 0.68), Color(0.80, 0.75, 0.68), Color(0.84, 0.83, 0.80)]
const EARTH := Color(0.92, 0.80, 0.68)
const BED := Color(0.72, 0.58, 0.46)
const AGAVE := Color(0.36, 0.48, 0.38)
const PLANT_STEP := 11.0
const FULL := 1000.0


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	for shape: Dictionary in shapes(area):
		if lod == 0:
			_near(forge, shape)
		else:
			_far(forge, shape)
	if lod == 0:
		_plants(forge, area)


## Todas las figuras que tocan el área, ya recortadas.
static func shapes(area: Rect2) -> Array[Dictionary]:
	var raw: Array[Dictionary] = []
	for block: Dictionary in Blocks.all():
		var curb: Rect2 = block["curb"]
		if curb.intersects(area) and not curb.intersects(Layout.RING):
			raw.append(_block(block))
	if Layout.PLAZA.intersects(area):
		raw.append_array(_plaza())
	raw.append_array(_medians(area))
	var out: Array[Dictionary] = []
	for shape: Dictionary in raw:
		var cut := Outline.clip(shape, area)
		if (cut["corners"] as PackedVector2Array).size() >= 3:
			out.append(cut)
	return out


static func _block(block: Dictionary) -> Dictionary:
	var curb: Rect2 = block["curb"]
	var lot: Rect2 = block["lot"]
	var s: int = block["sides"]
	var widths := PackedFloat32Array([curb.end.y - lot.end.y, curb.end.x - lot.end.x,
		lot.position.y - curb.position.y, lot.position.x - curb.position.x])
	var on: Array[bool] = [s & Blocks.S != 0, s & Blocks.E != 0, s & Blocks.N != 0, s & Blocks.W != 0]
	var radii := PackedFloat32Array()
	for i: int in 4:
		var both := on[(i + 3) % 4] and on[i]
		radii.append(maxf(widths[(i + 3) % 4], widths[i]) + 1.6 if both else 0.0)
	return {"corners": Outline.rect_corners(curb), "widths": widths, "radii": radii,
		"kind": Kind.BLOCK, "sector": block["sector"], "seed": block["seed"], "reserved": block["reserved"]}


## Las dos manzanas en C que abrazan la glorieta y la isla central.
static func _plaza() -> Array[Dictionary]:
	var p := Layout.PLAZA
	var ring := Layout.RING
	var a: float = Map.HALF[Map.Road.AVENIDA]
	var west := PackedVector2Array([Vector2(p.position.x, p.end.y), Vector2(-a, p.end.y),
		Vector2(-a, ring.end.y), Vector2(ring.position.x, ring.end.y), ring.position,
		Vector2(-a, ring.position.y), Vector2(-a, p.position.y), p.position])
	var east := PackedVector2Array()
	for i: int in west.size():
		var q := west[west.size() - 1 - i]
		east.append(Vector2(-q.x, q.y))
	var walk: float = Map.WALK[Map.Road.CALLE]
	var wide: float = Map.WALK[Map.Road.AVENIDA]
	var base := {"kind": Kind.BLOCK, "sector": Map.Sector.CHIHUAHUA, "seed": 7, "reserved": true}
	var left := base.merged({"corners": west,
		"widths": PackedFloat32Array([walk, wide, wide, wide, wide, wide, walk, walk]),
		"radii": PackedFloat32Array([4.6, 5.1, 5.1, 6.0, 6.0, 5.1, 5.1, 4.6])})
	var right := base.merged({"corners": east,
		"widths": PackedFloat32Array([walk, wide, wide, wide, wide, wide, walk, walk]),
		"radii": PackedFloat32Array([4.6, 5.1, 5.1, 6.0, 6.0, 5.1, 5.1, 4.6])})
	var r := Layout.ISLAND_RADIUS
	return [left, right, base.merged({"corners": Outline.rect_corners(Layout.ISLAND), "kind": Kind.ISLAND,
		"widths": PackedFloat32Array([5.0, 5.0, 5.0, 5.0]), "radii": PackedFloat32Array([r, r, r, r])}, true)]


static func _medians(area: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		if road[4] != Map.Road.AVENIDA or not Map.road_rect(road).intersects(area):
			continue
		var m: float = Map.MEDIAN[Map.Road.AVENIDA]
		for span: PackedFloat32Array in Layout.spans(i):
			var body := Layout.body(span)
			var r := Layout.strip(road, -m, m, body.x, body.y)
			if r.intersects(area):
				out.append({"corners": Outline.rect_corners(r), "widths": PackedFloat32Array([m, m, m, m]),
					"radii": PackedFloat32Array([1.4, 1.4, 1.4, 1.4]), "kind": Kind.MEDIAN,
					"sector": Map.sector_at(r.get_center().y), "seed": i, "reserved": false})
	return out


static func _near(forge: Forge, shape: Dictionary) -> void:
	var corners: PackedVector2Array = shape["corners"]
	var widths: PackedFloat32Array = shape["widths"]
	var radii: PackedFloat32Array = shape["radii"]
	var kind: int = shape["kind"]
	var sector: int = shape["sector"]
	forge.paint(Forge.Layer.ASPHALT, Color(0.80, 0.80, 0.82)).ambient(0.9, 0.9)
	Outline.fill_corners(forge, corners, radii)
	# En México las esquinas y las narices de camellón van pintadas de amarillo.
	var pick := func(arc: int) -> void:
		var yellow := sector != Map.Sector.EL_PASO and arc >= 0 and kind != Kind.ISLAND
		forge.paint(Forge.Layer.CONCRETE, CURB_YELLOW if yellow else CURB_PLAIN, Forge.Mode.PAINT)
	var crown := Outline.curb(forge, corners, widths, radii, kind == Kind.BLOCK, pick)
	var paved := func(_arc: int) -> void:
		forge.paint(Forge.Layer.SIDEWALK, WALKS[sector])
	var inner := Outline.CURB_STEPS[-1]
	if kind != Kind.MEDIAN:
		Outline.walk(forge, corners, widths, radii, crown, paved)
		inner = FULL
	_paint_inside(forge, shape)
	forge.polygon(Outline.distinct(Outline.loop(corners, widths, radii, inner)), Outline.HEIGHT)


## De lejos: banqueta y lote planos, sin guarnición ni esquinas redondas.
static func _far(forge: Forge, shape: Dictionary) -> void:
	var corners: PackedVector2Array = shape["corners"]
	var widths: PackedFloat32Array = shape["widths"]
	var square := PackedFloat32Array()
	square.resize(corners.size())
	var kinds := Outline.spans(square)
	var flat := Outline.heights(kinds, false)
	var outer := Outline.loop(corners, widths, square, 0.0)
	var inner := outer
	forge.ambient(1.0, 1.0)
	if shape["kind"] != Kind.MEDIAN:
		inner = Outline.loop(corners, widths, square, FULL)
		var tone: Color = WALKS[shape["sector"]]
		Outline.band(forge, outer, inner, flat, flat, kinds, widths,
			func(_arc: int) -> void: forge.paint(Forge.Layer.SIDEWALK, tone))
	_paint_inside(forge, shape)
	forge.polygon(Outline.distinct(inner), Outline.HEIGHT)


static func _paint_inside(forge: Forge, shape: Dictionary) -> void:
	forge.ambient(1.0, 1.0)
	if shape["kind"] == Kind.MEDIAN:
		forge.paint(Forge.Layer.DIRT, BED)
	elif shape["kind"] == Kind.ISLAND:
		forge.paint(Forge.Layer.SIDEWALK, Color(0.86, 0.74, 0.62))
	elif shape["reserved"] or shape["seed"] % 3 != 0 or shape["sector"] == Map.Sector.EL_PASO:
		forge.paint(Forge.Layer.CONCRETE, PAVED[shape["sector"]])
	else:
		forge.paint(Forge.Layer.DIRT, EARTH)


## Magueyes sobre el eje de los camellones de avenida.
static func _plants(forge: Forge, area: Rect2) -> void:
	forge.paint(Forge.Layer.SMOOTH, AGAVE).ambient(0.45, 1.0)
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		if road[4] != Map.Road.AVENIDA or not Map.road_rect(road).intersects(area):
			continue
		for span: PackedFloat32Array in Layout.spans(i):
			var body := Layout.body(span)
			var s := body.x + 5.0
			while s < body.y - 4.0:
				var p := Vector2(road[1], s) if road[0] == Map.NS else Vector2(s, road[1])
				if area.has_point(p):
					_agave(forge, Vector3(p.x, Outline.HEIGHT, p.y), Layout.chance(p.x + 3.0, p.y))
				s += PLANT_STEP


static func _agave(forge: Forge, at: Vector3, pick: float) -> void:
	var tall := 0.5 + pick * 0.45
	for i: int in 7:
		var angle := TAU * (i / 7.0 + pick)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-out.z, 0.0, out.x) * 0.09
		var root := at + out * 0.06
		var tip := at + out * tall * (0.5 + 0.35 * (i % 3) * 0.5) + Vector3.UP * tall * (1.0 - 0.22 * (i % 3))
		forge.tri(root + side, root - side, tip)
		forge.tri(root - side, root + side, tip)


## Banquetas y camellones sólidos: dos cajas cruzadas dejan libre la esquina redonda.
static func boxes(area: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for shape: Dictionary in shapes(area):
		var radii: PackedFloat32Array = shape["radii"]
		var rects := Layout.solid_rects(shape["corners"])
		var bite := 0.0
		for r: float in radii:
			bite = maxf(bite, r * 0.3)
		for r: Rect2 in rects:
			var trim := minf(bite, minf(r.size.x, r.size.y) * 0.3)
			if trim < 0.1:
				Layout.push_box(out, r, Outline.HEIGHT, 0.6)
				continue
			Layout.push_box(out, r.grow_individual(-trim, 0.0, -trim, 0.0), Outline.HEIGHT, 0.6)
			Layout.push_box(out, r.grow_individual(0.0, -trim, 0.0, -trim), Outline.HEIGHT, 0.6)
	return out
