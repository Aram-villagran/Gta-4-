extends RefCounted
## Canal del Río Bravo entre Juárez y El Paso: corona, talud de concreto, berma de
## servicio, segundo talud y plantilla con lodo y bancos de arena. En los extremos lo
## cierra una presa derivadora con compuertas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Grid := preload("res://scripts/corridor/ground/grid.gd")

## Media sección: (distancia al borde, altura). La lámina empieza a los 20 m, dentro
## del concreto, para que no enseñe su canto.
const SIDE: Array[Vector2] = [Vector2(0, 0), Vector2(2.6, 0), Vector2(10, -1.7), Vector2(20.4, -1.82), Vector2(22, -2.45), Vector2(30, -5.0)]
const TONES: Array[Color] = [Color(0.90, 0.88, 0.84), Color(0.86, 0.84, 0.80), Color(0.78, 0.75, 0.70), Color(0.62, 0.58, 0.52), Color(0.44, 0.41, 0.36)]
const MUD := Color(0.56, 0.47, 0.38)
const SANDBAR := Color(0.80, 0.79, 0.76)
const JOINT := Color(0.30, 0.29, 0.27)
## Cortes de la plantilla a lo ancho, medidos desde el borde norte.
const BED_CUTS: Array[float] = [30, 38, 47, 56, 64, 72, 78, 82, 86, 92, 98, 104, 110]
## Bancos que asoman del agua: (centro x, media longitud). Van a 88 m del borde norte.
const BARS: Array[Vector2] = [Vector2(-470, 95), Vector2(-120, 60), Vector2(390, 120)]
const BAR_AT := 87.0
const BAR_TOP := -1.95
const WEIR := 746.0


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	var step: float = [12.5, 50.0, 125.0][clampi(lod, 0, 2)]
	var from := area.position.x
	var north := Map.CHANNEL.position.y
	var south := Map.CHANNEL.end.y
	for i: int in SIDE.size() - 1:
		_bank(forge, area, north + SIDE[i].x, north + SIDE[i + 1].x, SIDE[i].y, SIDE[i + 1].y, i)
		_bank(forge, area, south - SIDE[i + 1].x, south - SIDE[i].x, SIDE[i + 1].y, SIDE[i].y, i)
	_bed(forge, area, step)
	if lod == 0:
		while from < area.end.x:
			_joints(forge, area, from)
			from += 10.0
	for side: float in [-1.0, 1.0]:
		if area.has_point(Vector2(side * WEIR, area.get_center().y)):
			_weir(forge, area, side, lod)


## Losa larga de un talud. La celda corta el canal en z = -4750, a media plantilla.
static func _bank(forge: Forge, area: Rect2, z0: float, z1: float, y0: float, y1: float, tone: int) -> void:
	if (z0 + z1) * 0.5 < area.position.y or (z0 + z1) * 0.5 > area.end.y:
		return
	forge.paint(Forge.Layer.CONCRETE, TONES[tone]).ambient(1.0 if tone < 3 else 0.7, 1.0)
	forge.quad(Vector3(area.position.x, y1, z1), Vector3(area.end.x, y1, z1),
		Vector3(area.end.x, y0, z0), Vector3(area.position.x, y0, z0))


## Junta de colado sobre los dos taludes de cada margen.
static func _joints(forge: Forge, area: Rect2, x: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, JOINT, Forge.Mode.PAINT).ambient(1.0, 1.0)
	for i: int in [0, 1, 2]:
		var a := SIDE[i]
		var b := SIDE[i + 1]
		for edge: float in [1.0, -1.0]:
			var z0 := (Map.CHANNEL.position.y if edge > 0.0 else Map.CHANNEL.end.y) + edge * a.x
			var z1 := z0 + edge * (b.x - a.x)
			if not area.has_point(Vector2(x, (z0 + z1) * 0.5)):
				continue
			var up := Vector3.UP * 0.014
			var high := [Vector3(x, a.y, z0) + up, Vector3(x + 0.05, a.y, z0) + up]
			var low := [Vector3(x, b.y, z1) + up, Vector3(x + 0.05, b.y, z1) + up]
			if edge > 0.0:
				forge.quad(low[0], low[1], high[1], high[0])
			else:
				forge.quad(high[0], high[1], low[1], low[0])


static func bed(x: float, off: float) -> float:
	var toe := smoothstep(30.0, 38.0, off) * (1.0 - smoothstep(102.0, 110.0, off))
	var y := SIDE[-1].y + (Shape._grain.get_noise_2d(x * 0.8, off * 1.5) * 0.7 - 0.2) * toe
	return lerpf(y, BAR_TOP + Shape._grain.get_noise_2d(x * 2.0, off * 3.0) * 0.12, _bar(x, off))


static func _bar(x: float, off: float) -> float:
	var most := 0.0
	for bar: Vector2 in BARS:
		var reach := Vector2((x - bar.x) / bar.y, (off - BAR_AT) / 13.0).length()
		most = maxf(most, 1.0 - smoothstep(0.55, 1.0, reach))
	return most


static func _bed(forge: Forge, area: Rect2, step: float) -> void:
	var offs := PackedFloat32Array()
	var north := Map.CHANNEL.position.y
	var cuts: Array[float] = BED_CUTS.duplicate()
	cuts.append(-4750.0 - north)
	cuts.sort()
	for off: float in cuts:
		if north + off >= area.position.y and north + off <= area.end.y and (step < 50.0 or offs.is_empty() or off in [80.0, 110.0]):
			offs.append(off)
	var columns := roundi(area.size.x / step) + 1
	var base := forge.vertex_count()
	for off: float in offs:
		for i: int in columns:
			var x := area.position.x + i * step
			var bar := _bar(x, off)
			forge.paint(Forge.Layer.SAND, MUD.lerp(SANDBAR, bar), Forge.Mode.TERRAIN)
			var dy := (bed(x, off + 1.0) - bed(x, off - 1.0)) * 0.5
			var dx := (bed(x + 1.0, off) - bed(x - 1.0, off)) * 0.5
			forge._vertex(Vector3(x, bed(x, off), north + off), Vector3(-dx, 1.0, -dy).normalized(), Vector2(x, off), 0.8)
	Grid.fill(forge, base, columns, offs.size())


## Derivadora: pilas, compuertas y losa de maniobras a lo ancho del cauce.
static func _weir(forge: Forge, area: Rect2, side: float, lod: int) -> void:
	var x := side * 748.0
	var z := maxf(Map.CHANNEL.position.y, area.position.y)
	var end := minf(Map.CHANNEL.end.y, area.end.y)
	forge.paint(Forge.Layer.CONCRETE, TONES[1]).ambient(0.5, 1.0)
	forge.box(Vector3(x, 1.75, (z + end) * 0.5), Vector3(4.0, 0.5, end - z), "")
	forge.box(Vector3(x + side * 1.6, -2.0, (z + end) * 0.5), Vector3(0.6, 7.0, end - z), "bt")
	while z < end - 0.5:
		forge.paint(Forge.Layer.CONCRETE, TONES[1]).ambient(0.5, 1.0)
		forge.box(Vector3(x - side * 0.4, -1.6, z + 0.6), Vector3(3.4, 6.2, 1.2), "bt")
		forge.paint(Forge.Layer.SMOOTH, Color(0.46, 0.22, 0.14), Forge.Mode.METAL, 90, 170).ambient(0.5, 1.0)
		forge.box(Vector3(x, -1.8, z + 5.6), Vector3(0.2, 6.4, 8.8), "btns")
		if lod == 0:
			for rise: float in [-1.4, -0.2, 1.0]:
				forge.box(Vector3(x - side * 0.2, rise, z + 5.6), Vector3(0.24, 0.2, 8.8), "ns")
			forge.box(Vector3(x, 2.5, z + 5.6), Vector3(1.0, 1.0, 1.4), "b")
		z += 10.0


static func boxes(out: PackedFloat32Array, area: Rect2) -> void:
	var c := Map.CHANNEL
	var steps: Array[Vector2] = [Vector2(0, 0), Vector2(3.4, -0.35), Vector2(4.9, -0.7), Vector2(6.4, -1.05),
		Vector2(7.9, -1.4), Vector2(9.4, -1.75), Vector2(21, -2.4), Vector2(23, -3.2), Vector2(25.5, -4.0), Vector2(28, -4.7), Vector2(30, -5.0)]
	for i: int in steps.size() - 1:
		var deep := steps[i + 1].x - steps[i].x
		for z: float in [c.position.y + steps[i].x, c.end.y - steps[i + 1].x]:
			for r: Rect2 in Layout.clipped([Rect2(c.position.x, z, c.size.x, deep)] as Array[Rect2], area):
				Layout.push_box(out, r, steps[i].y, 1.0)
	var rects: Array[Array] = [[Rect2(c.position.x, c.position.y + 30.0, c.size.x, c.size.y - 60.0), SIDE[-1].y]]
	for bar: Vector2 in BARS:
		rects.append([Rect2(bar.x - bar.y * 0.6, c.position.y + BAR_AT - 7.0, bar.y * 1.2, 14.0), BAR_TOP])
	for side: float in [-1.0, 1.0]:
		rects.append([Rect2(side * 748.0 - 2.0, c.position.y, 4.0, c.size.y), 2.0])
	for part: Array in rects:
		for r: Rect2 in Layout.clipped([part[0]] as Array[Rect2], area):
			Layout.push_box(out, r, part[1], 1.0 if part[1] < 0.0 else 7.0)
