extends RefCounted
## Vasos de agua como agujeros reales en el piso: la presa El Rejón y el canal del Río
## Bravo. La lámina de agua la pone otro sistema a `Map.WATER_LEVEL`.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Grid := preload("res://scripts/corridor/ground/grid.gd")
const Dam := preload("res://scripts/corridor/ground/water_dam.gd")
const Channel := preload("res://scripts/corridor/ground/water_channel.gd")
const Malecon := preload("res://scripts/corridor/ground/malecon.gd")

## Perfil de la orilla: (distancia al borde, altura). A los 10 m, donde empieza la lámina,
## el fondo todavía queda por encima del nivel para que el agua no muestre su canto.
const SHORE: Array[Vector2] = [Vector2(0, 0), Vector2(5, -0.30), Vector2(10, -0.68), Vector2(12, -1.0),
	Vector2(20, -3.0), Vector2(32, -5.4), Vector2(45, -6.0)]
const XS: Array[float] = [-750, -745, -740, -738, -730, -718, -705, -690, -670, -645, -620, -590, -560, -530,
	-518, -510, -500, -492, -490, -485, -480]
const ZS: Array[float] = [4640, 4649, 4651, 4656, 4662, 4672, 4690, 4720, 4750, 4780, 4810, 4840, 4870, 4900, 4935,
	4970, 5000, 5030, 5060, 5090, 5120, 5150, 5180, 5205, 5218, 5228, 5240, 5248, 5250, 5255, 5260]
const XS_FAR: Array[float] = [-750, -740, -730, -705, -600, -518, -500, -490, -480]
const ZS_FAR: Array[float] = [4640, 4649, 4651, 4672, 4750, 4875, 5000, 5125, 5228, 5250, 5260]
const BED_TINT := Color(0.62, 0.56, 0.48)
const STONE := Color(0.66, 0.68, 0.70)
const FLOOR_THICK := 1.0


static func build_cell(forge: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	forge.xf = Transform3D.IDENTITY
	if Layout.LAKE.intersects(area):
		_basin(forge, area, lod)
		if lod == 0:
			_boulders(forge, area)
		Dam.build(forge, area, lod)
		Malecon.build(forge, area, lod)
	if Map.CHANNEL.intersects(area):
		Channel.build(forge, area, lod)
	forge.xf = Transform3D.IDENTITY


## Fondo de la presa en (x, z), ya unido a la berma del borde poniente.
static func bed(x: float, z: float) -> float:
	var lake := Layout.LAKE
	var d := minf(minf(x - lake.position.x, lake.end.x - x), lake.end.y - z)
	var north := z - lake.position.y
	# Tras la cortina no hay playa: el paramento baja directo al fondo.
	if x < Dam.WEST:
		d = minf(d, north)
	var y := _profile(d)
	if x >= Dam.WEST and north <= Dam.TOE:
		y = 0.0 if north < Dam.TOE - 1.0 else y
	var rough := Shape._grain.get_noise_2d(x * 1.7, z * 1.7) * 0.5
	y += rough * smoothstep(10.0, 18.0, d) + rough * 0.18 * smoothstep(0.0, 5.0, d) * (1.0 - smoothstep(8.0, 12.0, d))
	return y + Shape.height(x, z) * (1.0 - smoothstep(0.0, 11.0, minf(d, north)))


static func _profile(d: float) -> float:
	for i: int in SHORE.size() - 1:
		if d < SHORE[i + 1].x:
			return lerpf(SHORE[i].y, SHORE[i + 1].y, maxf(d - SHORE[i].x, 0.0) / (SHORE[i + 1].x - SHORE[i].x))
	return SHORE[-1].y


static func _within(cuts: Array[float], from: float, to: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for value: float in cuts:
		if value >= from and value <= to:
			out.append(value)
	return out


static func _basin(forge: Forge, area: Rect2, lod: int) -> void:
	var xs := _within(XS if lod == 0 else XS_FAR, area.position.x, area.end.x)
	var zs := _within(ZS if lod == 0 else ZS_FAR, area.position.y, area.end.y)
	var base := forge.vertex_count()
	for z: float in zs:
		for x: float in xs:
			var y := bed(x, z)
			var wet := smoothstep(-0.55, -1.4, y)
			var tone := Layout.SAND_TINT.lerp(STONE, 0.75).lerp(BED_TINT, wet)
			forge.paint(Forge.Layer.SAND, tone, Forge.Mode.TERRAIN, 0, roundi(lerpf(150.0, 60.0, wet)))
			forge._vertex(Vector3(x, y, z), Shape.slope_normal(bed, x, z, 1.5), Vector2(x, z), lerpf(1.0, 0.6, wet))
	Grid.fill(forge, base, xs.size(), zs.size())


## Piedra suelta sobre la línea de agua, densa en la orilla y nula sobre la cortina.
static func _boulders(forge: Forge, area: Rect2) -> void:
	var lake := Layout.LAKE
	forge.paint(Forge.Layer.CLIFF, STONE)
	for i: int in 420:
		var pick := Vector2(Layout.chance(i * 7.3, 1.7), Layout.chance(2.9, i * 5.1))
		var off := 3.0 + 9.0 * Layout.chance(i * 1.3, i * 2.7)
		var p := Vector2(lake.position.x + pick.x * lake.size.x, lake.end.y - off)
		if i % 7 < 3:
			p = Vector2(lake.end.x - off, lake.position.y + 24.0 + pick.y * (lake.size.y - 24.0))
		elif i % 7 < 5:
			p = Vector2(lake.position.x + off, lake.position.y + 12.0 + pick.y * (lake.size.y - 12.0))
		if area.has_point(p):
			_boulder(forge, Vector3(p.x, bed(p.x, p.y) - 0.15, p.y), 0.25 + pick.x * 0.75, pick.y * TAU)


static func _boulder(forge: Forge, at: Vector3, size: float, spin: float) -> void:
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for i: int in 5:
		var angle := spin + TAU * i / 5.0
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var wobble := 0.75 + 0.5 * Layout.chance(at.x + i, at.z)
		low.append(at + out * size * wobble)
		high.append(at + out * size * wobble * 0.62 + Vector3.UP * size * (0.55 + 0.35 * Layout.chance(at.z, at.x + i)))
	var top := at + Vector3(0.1, size * 1.0, -0.06)
	for i: int in 5:
		var j := (i + 1) % 5
		forge.ambient(0.5, 0.95)
		forge.quad(low[j], low[i], high[i], high[j])
		forge.ambient(1.0, 1.0)
		forge.tri(high[j], high[i], top)


## Fondo, taludes en escalones y corona de la cortina.
static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var area := Map.cell_rect(cell)
	var out := PackedFloat32Array()
	if Layout.LAKE.intersects(area):
		_basin_boxes(out, area)
		Dam.boxes(out, area)
		Malecon.boxes(out, area)
	if Map.CHANNEL.intersects(area):
		Channel.boxes(out, area)
	return out


static func _basin_boxes(out: PackedFloat32Array, area: Rect2) -> void:
	var lake := Layout.LAKE
	var edges: Array[float] = [0.0, 5.0, 9.0, 12.0, 15.0, 20.0, 28.0, 40.0]
	for i: int in edges.size() - 1:
		var outer := lake.grow_individual(-edges[i], 0.0, -edges[i], -edges[i])
		var inner := lake.grow_individual(-edges[i + 1], 0.0, -edges[i + 1], -edges[i + 1])
		var top := _profile((edges[i] + edges[i + 1]) * 0.5)
		for r: Rect2 in Layout.clipped(Layout.subtract([outer] as Array[Rect2], [inner] as Array[Rect2]), area):
			Layout.push_box(out, r, top, FLOOR_THICK)
	var floor_rect := lake.grow_individual(-40.0, 0.0, -40.0, -40.0)
	for r: Rect2 in Layout.clipped([floor_rect] as Array[Rect2], area):
		Layout.push_box(out, r, SHORE[-1].y, FLOOR_THICK)


## Piso general de la celda con el tope en y = 0, salvo donde hay agua o cauce.
static func floor_boxes(cell: Vector2i) -> PackedFloat32Array:
	var area := Map.cell_rect(cell)
	var out := PackedFloat32Array()
	for r: Rect2 in Layout.subtract([area] as Array[Rect2], Layout.clipped([Layout.LAKE, Map.CHANNEL] as Array[Rect2], area)):
		Layout.push_box(out, r, 0.0, FLOOR_THICK)
	return out
