extends RefCounted
## Canal del Río Bravo entre Juárez y El Paso: corona, talud de concreto manchado, lecho
## ancho de arena con islotes y un hilo de agua al centro que solo es hondo en la poza
## del puente. En los extremos lo cierra una presa derivadora con compuertas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Grid := preload("res://scripts/corridor/ground/grid.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

## Media sección: (distancia al borde, altura).
const SIDE: Array[Vector2] = [Vector2(0, 0), Vector2(3.0, 0), Vector2(18.0, -4.85), Vector2(22.0, -4.98)]
const TONES: Array[Color] = [Color(0.90, 0.88, 0.84), Color(0.86, 0.84, 0.80), Color(0.68, 0.64, 0.58)]
const MUD := Color(0.36, 0.40, 0.42)
const SAND := Color(0.62, 0.76, 0.92)
const SCRUB := Color(0.42, 0.58, 0.42)
const JOINT := Color(0.30, 0.29, 0.27)
const STAIN := Color(0.40, 0.37, 0.33)
## Cortes de la plantilla a lo ancho, medidos desde el borde norte. El 80 es el borde de
## la celda (z = -4750) y los de MID bastan para la malla lejana.
const BED_CUTS: Array[float] = [22, 28, 35, 42, 50, 56, 60, 62.5, 65, 67.5, 70, 72.5, 75, 77.5, 80, 84, 90, 98, 106, 112, 118]
const MID_CUTS: Array[float] = [22, 60, 65, 70, 75, 80, 118]
const BED := -5.02
const SHALLOW := -5.8
const DEEP := -7.6
## Media longitud de la poza a los lados de x = 0 y tramo en que vuelve a ser somera.
const POOL := Vector2(46.0, 74.0)
const WEIR := 746.0
## Huella de los escalones de colisión del talud: 14 de unos 33 cm de alto.
const PASO := 15.0 / 14.0


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	var step: float = [6.25, 31.25, 62.5][clampi(lod, 0, 2)]
	var north := Map.CHANNEL.position.y
	var south := Map.CHANNEL.end.y
	for i: int in SIDE.size() - 1:
		_bank(forge, area, north + SIDE[i].x, north + SIDE[i + 1].x, SIDE[i].y, SIDE[i + 1].y, i)
		_bank(forge, area, south - SIDE[i + 1].x, south - SIDE[i].x, SIDE[i + 1].y, SIDE[i].y, i)
	_bed(forge, area, step)
	if lod == 0:
		var x := area.position.x
		while x < area.end.x:
			_joints(forge, area, x)
			x += 10.0
		_stains(forge, area)
	if lod < 2:
		_lema(forge, area)
	for side: float in [-1.0, 1.0]:
		if area.has_point(Vector2(side * WEIR, area.get_center().y)):
			_weir(forge, area, side, lod)


## Losa larga de un talud. La celda corta el canal en z = -4750, a media plantilla.
static func _bank(forge: Forge, area: Rect2, z0: float, z1: float, y0: float, y1: float, tone: int) -> void:
	if (z0 + z1) * 0.5 < area.position.y or (z0 + z1) * 0.5 > area.end.y:
		return
	forge.paint(Forge.Layer.CONCRETE, TONES[tone]).ambient(1.0 if tone < 2 else 0.8, 1.0)
	forge.quad(Vector3(area.position.x, y1, z1), Vector3(area.end.x, y1, z1),
		Vector3(area.end.x, y0, z0), Vector3(area.position.x, y0, z0))


## Franja pegada al talud entre dos distancias al borde. `edge` 1 es la margen norte.
static func _franja(forge: Forge, area: Rect2, edge: float, x0: float, x1: float, a: Vector2, b: Vector2, alza: float) -> void:
	var z0 := (Map.CHANNEL.position.y if edge > 0.0 else Map.CHANNEL.end.y) + edge * a.x
	var z1 := z0 + edge * (b.x - a.x)
	if not area.has_point(Vector2(clampf(x0, area.position.x, area.end.x), (z0 + z1) * 0.5)):
		return
	var high := [Vector3(x0, a.y + alza, z0), Vector3(x1, a.y + alza, z0)]
	var low := [Vector3(x0, b.y + alza, z1), Vector3(x1, b.y + alza, z1)]
	if edge > 0.0:
		forge.quad(low[0], low[1], high[1], high[0])
	else:
		forge.quad(high[0], high[1], low[1], low[0])


## Junta de colado sobre los dos taludes.
static func _joints(forge: Forge, area: Rect2, x: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, JOINT, Forge.Mode.PAINT).ambient(1.0, 1.0)
	for i: int in [0, 1]:
		for edge: float in [1.0, -1.0]:
			_franja(forge, area, edge, x, x + 0.06, SIDE[i], SIDE[i + 1], 0.014)


## Escurrimientos, línea de creciente y bocas de drenaje.
static func _stains(forge: Forge, area: Rect2) -> void:
	for edge: float in [1.0, -1.0]:
		forge.paint(Forge.Layer.CONCRETE, STAIN.lightened(0.25)).ambient(0.9, 1.0)
		_franja(forge, area, edge, area.position.x, area.end.x, talud(0.80), talud(1.0), 0.01)
		var x := area.position.x + 4.0
		while x < area.end.x - 6.0:
			var azar := Layout.chance(x, edge * 31.0)
			forge.paint(Forge.Layer.CONCRETE, STAIN.lightened(azar * 0.3)).ambient(0.8, 1.0)
			_franja(forge, area, edge, x, x + 0.5 + azar * 2.0, talud(0.05 + azar * 0.4), talud(0.99), 0.017)
			if azar > 0.82:
				_boca(forge, area, edge, x + 1.0)
			x += 5.0 + azar * 9.0


static func talud(t: float) -> Vector2:
	return SIDE[1].lerp(SIDE[2], t)


static func _boca(forge: Forge, area: Rect2, edge: float, x: float) -> void:
	var p := talud(0.55)
	var z := (Map.CHANNEL.position.y if edge > 0.0 else Map.CHANNEL.end.y) + edge * p.x
	if not area.has_point(Vector2(x, z)):
		return
	forge.paint(Forge.Layer.CONCRETE, TONES[1]).ambient(0.7, 1.0)
	forge.box(Vector3(x, p.y + 0.2, z), Vector3(2.0, 1.6, 1.6))
	forge.paint(Forge.Layer.SMOOTH, Color(0.03, 0.03, 0.03)).ambient(0.3, 0.4)
	forge.box(Vector3(x, p.y + 0.1, z + edge * 0.81), Vector3(1.2, 1.0, 0.04), "b")


## Lema pintado sobre el talud de Juárez, legible desde el puente y desde El Paso.
static func _lema(forge: Forge, area: Rect2) -> void:
	var base := Vector3(-118.0, talud(0.86).y + 0.03, Map.CHANNEL.end.y - talud(0.86).x)
	if not area.has_point(Vector2(base.x, base.z)):
		return
	var antes := forge.xf
	var sube := Vector3(0.0, SIDE[1].y - SIDE[2].y, SIDE[2].x - SIDE[1].x).normalized()
	var frente := Vector3(0.0, sube.z, -sube.y)
	forge.xf = Transform3D(Basis(sube.cross(frente), sube, frente), base)
	forge.paint(Forge.Layer.CONCRETE, Color(0.94, 0.93, 0.90), Forge.Mode.PAINT).ambient(1.0, 1.0)
	Letras.write(forge, "EL RÍO NOS UNE", 9.0, 0.02)
	forge.xf = antes


## Hondura del cauce: 1 en el hilo de agua y 0 en la arena.
static func cauce(x: float, off: float) -> float:
	var poza := 1.0 - smoothstep(POOL.x, POOL.y, absf(x))
	var eje := 70.0 + sin(x / 47.0) * 2.6 * (1.0 - poza)
	var medio := lerpf(4.6 + sin(x / 19.0) * 1.1, 7.6, poza)
	return 1.0 - smoothstep(medio - 2.6, medio + 1.6, absf(off - eje))


static func bed(x: float, off: float) -> float:
	var orilla := smoothstep(22.0, 32.0, off) * (1.0 - smoothstep(108.0, 118.0, off))
	var arena := lerpf(SIDE[-1].y, BED + 0.1 + Shape._grain.get_noise_2d(x * 1.3, off * 2.2) * 0.22, orilla)
	var hondo := lerpf(SHALLOW, DEEP, 1.0 - smoothstep(POOL.x, POOL.y, absf(x)))
	return lerpf(arena, hondo, cauce(x, off))


static func _tono(x: float, off: float) -> Color:
	var mata := clampf(Shape._grain.get_noise_2d(x * 0.9 + 70.0, off * 1.6) * 2.4, 0.0, 1.0)
	return SAND.lerp(SCRUB, mata * 0.7).lerp(MUD, clampf(cauce(x, off) * 3.0, 0.0, 1.0))


static func _bed(forge: Forge, area: Rect2, step: float) -> void:
	var offs := PackedFloat32Array()
	var north := Map.CHANNEL.position.y
	for off: float in (BED_CUTS if step < 10.0 else MID_CUTS):
		if north + off >= area.position.y and north + off <= area.end.y:
			offs.append(off)
	if offs.size() < 2:
		return
	var columns := roundi(area.size.x / step) + 1
	var base := forge.vertex_count()
	for off: float in offs:
		for i: int in columns:
			var x := area.position.x + i * step
			forge.paint(Forge.Layer.SAND, _tono(x, off), Forge.Mode.TERRAIN)
			var dy := (bed(x, off + 1.0) - bed(x, off - 1.0)) * 0.5
			var dx := (bed(x + 1.0, off) - bed(x - 1.0, off)) * 0.5
			forge._vertex(Vector3(x, bed(x, off), north + off), Vector3(-dx, 1.0, -dy).normalized(), Vector2(x, off), 0.9)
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
	for i: int in 15:
		var t := maxf(i - 1, 0) * PASO
		var from := 0.0 if i == 0 else 3.0 + t
		var deep := 3.0 if i == 0 else PASO
		for z: float in [c.position.y + from, c.end.y - from - deep]:
			for r: Rect2 in Layout.clipped([Rect2(c.position.x, z, c.size.x, deep)] as Array[Rect2], area):
				Layout.push_box(out, r, -i * 0.335, 1.0)
	var rio: Rect2 = Map.WATER_RECT[Map.RIO_BRAVO]
	var poza := POOL.lerp(Vector2(POOL.y, 0.0), 0.35).x
	var hilo := rio.grow_individual(0.0, -2.0, 0.0, -2.0)
	var rects: Array[Array] = [
		[Rect2(c.position.x, c.position.y + 18.0, c.size.x, hilo.position.y - c.position.y - 18.0), BED],
		[Rect2(c.position.x, hilo.end.y, c.size.x, c.end.y - 18.0 - hilo.end.y), BED],
		[Rect2(hilo.position.x, hilo.position.y, hilo.size.x * 0.5 - poza, hilo.size.y), SHALLOW],
		[Rect2(poza, hilo.position.y, hilo.size.x * 0.5 - poza, hilo.size.y), SHALLOW],
		[Rect2(-poza, hilo.position.y, poza * 2.0, hilo.size.y), DEEP]]
	for side: float in [-1.0, 1.0]:
		rects.append([Rect2(side * 748.0 - 2.0, c.position.y, 4.0, c.size.y), 2.0])
	for part: Array in rects:
		for r: Rect2 in Layout.clipped([part[0]] as Array[Rect2], area):
			Layout.push_box(out, r, part[1], 1.0 if part[1] < 0.0 else 7.0)
