extends RefCounted
## Plaza San Jacinto, El Paso: manzana de 79 x 133 m con la fuente de los lagartos al
## centro, ocho andadores y ocho arriates con murete-banca. Origen en el centro de la
## manzana, piso 2 cm sobre la banqueta para no pelear con el que ya trae el lote.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Fuente := preload("res://scripts/corridor/pieces/san_jacinto_fuente.gd")
const Wells := preload("res://scripts/corridor/pieces/wells_fargo_base.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const FLOOR := 0.17
const WALL := 0.45
const CENTER := Vector3(2.0, 0.0, 0.0)
const HALF := Vector2(39.5, 66.5)
const STONE := Color(0.86, 0.78, 0.66)
const GRASS := Color(0.46, 0.62, 0.28)
## Arriates del cuadrante +X+Z. Los otros tres son su espejo. El primero toca el
## andador norte-sur y el segundo el oriente-poniente. Entre ambos pasa la diagonal.
const BEDS: Array[PackedVector2Array] = [
	[Vector2(2.5, 63.0), Vector2(33.7, 63.0), Vector2(6.14, 14.77), Vector2(2.5, 15.8)],
	[Vector2(15.8, 2.5), Vector2(9.6, 12.8), Vector2(36.0, 59.0), Vector2(36.0, 2.5)],
]
const DIAGONAL := Vector2(0.496, 0.868)


static func build(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	var home := forge.xf
	forge.xf = home * Transform3D(Basis.IDENTITY, CENTER)
	forge.paint(Forge.Layer.SIDEWALK, Color(0.92, 0.87, 0.80)).ambient(1.0)
	forge.box(Vector3(0.0, FLOOR * 0.5, 0.0), Vector3(HALF.x * 2.0, FLOOR, HALF.y * 2.0), "b")
	for quarter in 4:
		for i in BEDS.size():
			_bed(forge, _mirror(BEDS[i], quarter), quarter * 2 + i, lod)
	if lod > 0:
		Fuente.far(forge, lod)
	else:
		_paving(forge)
		Fuente.build(forge)
		_signs(forge)
	forge.xf = home
	forge.ambient(1.0)


## Cajas: brocal en cruz, mástiles y tres muros gruesos por arriate. El piso sólido lo
## pone la manzana.
## shortcut: el centro de los arriates queda sin relleno sólido, basta mientras nadie
## salte al pasto. Subir a colisión de malla si el tope de 30 cajas deja de aplicar.
static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array([
		CENTER.x, 0.4, 0.0, 14.6, 0.5, 9.8, 0.0,
		CENTER.x, 0.4, 0.0, 9.8, 0.5, 14.6, 0.0])
	for spot in Fuente.masts():
		out.append_array([spot.x + CENTER.x, 4.2, spot.y, 0.4, 8.2, 0.4, 0.0])
	var yaw := atan2(DIAGONAL.x, DIAGONAL.y)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			for wall: Array in [[4.0, 39.4, 3.0, 47.2, 0.0], [17.0, 62.0, 29.0, 2.0, 0.0], [18.1, 38.6, 2.6, 52.0, yaw],
					[25.25, 11.9, 21.5, 18.8, 0.0], [35.0, 40.0, 2.0, 37.4, 0.0], [23.9, 34.7, 3.0, 49.5, yaw]]:
				out.append_array([wall[0] * x + CENTER.x, 0.38, wall[1] * z, wall[2], WALL, wall[3], wall[4] * x * z])
	return out


## Sitios para el mobiliario instanciado, en el marco de la pieza: x, z, giro.
static func anchors() -> Dictionary:
	var lamps := PackedFloat32Array()
	var trees := PackedFloat32Array()
	var benches := PackedFloat32Array()
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			for spot: Vector2 in [Vector2(3.4, 20.0), Vector2(3.4, 40.0), Vector2(3.4, 60.0), Vector2(26.0, 3.4), Vector2(18.9, 38.5)]:
				lamps.append_array([spot.x * x + CENTER.x, spot.y * z, 0.0 if z > 0.0 else PI])
			for spot: Vector2 in [Vector2(7.5, 25.0), Vector2(8.0, 37.0), Vector2(9.0, 50.0), Vector2(21.0, 55.0), Vector2(20.0, 11.0), Vector2(31.0, 9.0), Vector2(28.0, 25.0), Vector2(32.0, 41.0)]:
				trees.append_array([spot.x * x + CENTER.x, spot.y * z, spot.x + spot.y * z])
			# De espaldas al murete y mirando al andador central.
			for along: float in [30.0, 50.0]:
				benches.append_array([2.0 * x + CENTER.x, along * z, -x * PI * 0.5])
			benches.append_array([24.0 * x + CENTER.x, 2.0 * z, 0.0 if z < 0.0 else PI])
	return {&"farol": lamps, &"arbol": trees, &"banca": benches}


static func _mirror(plan: PackedVector2Array, quarter: int) -> PackedVector2Array:
	var flip := Vector2(1.0 if quarter < 2 else -1.0, 1.0 if quarter % 2 == 0 else -1.0)
	var out := PackedVector2Array()
	for p in plan:
		out.append(p * flip)
	if flip.x * flip.y < 0.0:
		out.reverse()
	return out


## Polígono convexo encogido `by` metros. Conserva el orden de los vértices, cosa que
## Geometry2D.offset_polygon no promete y que el remate del murete necesita.
static func _inset(plan: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in plan.size():
		var p := plan[i]
		var a := (p - plan[i - 1]).normalized().orthogonal()
		var b := (plan[(i + 1) % plan.size()] - p).normalized().orthogonal()
		out.append(p + (a + b) * by / (1.0 + a.dot(b)))
	return out


static func _bed(forge: Forge, plan: PackedVector2Array, index: int, lod: int) -> void:
	forge.paint(Forge.Layer.DIRT, GRASS).ambient(0.9)
	if lod == 2:
		forge.polygon(plan, WALL)
		return
	var inner := _inset(plan, 0.4)
	forge.polygon(inner, WALL + 0.02)
	forge.paint(Forge.Layer.CONCRETE, STONE).ambient(0.5, 1.0)
	forge.prism(plan, FLOOR, WALL + 0.15, false)
	if lod == 1:
		return
	forge.ambient(1.0)
	for i in plan.size():
		var j := (i + 1) % plan.size()
		var top := WALL + 0.15
		forge.quad(_lift(plan[i], top), _lift(plan[j], top), _lift(inner[j], top), _lift(inner[i], top))
		forge.quad(_lift(inner[j], WALL), _lift(inner[i], WALL), _lift(inner[i], top), _lift(inner[j], top))
	var middle := (plan[0] + plan[1] + plan[2] + plan[3]) * 0.25
	for i in 4:
		var spot := plan[i].lerp(middle, 0.22 if i % 2 == 0 else 0.45)
		Wells.agave(forge, _lift(spot, WALL), index + i, 1.3 + 0.2 * (i % 3))


static func _lift(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Cenefas de tabique en los andadores y anillo alrededor de la fuente.
static func _paving(forge: Forge) -> void:
	forge.paint(Forge.Layer.BRICK_RED, Color(0.82, 0.70, 0.62)).ambient(0.9)
	var y := FLOOR + 0.012
	Fuente.ring(forge, 10.4, 8.6, y)
	Fuente.ring(forge, 14.6, 14.0, y)
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(0.0, FLOOR, side * 40.4), Vector3(1.6, 0.024, 51.6), "bnswe")
		forge.box(Vector3(side * 26.8, FLOOR, 0.0), Vector3(24.4, 0.024, 1.6), "bnswe")
	var home := forge.xf
	for i in 4:
		var yaw := atan2(DIAGONAL.x, DIAGONAL.y) * (1.0 if i % 2 == 0 else -1.0)
		forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
		forge.box(Vector3(0.0, FLOOR, 43.0 * (1.0 if i < 2 else -1.0)), Vector3(1.2, 0.024, 56.0), "bnswe")
	forge.xf = home


## Lápidas con el nombre en las cabeceras del andador norte-sur.
static func _signs(forge: Forge) -> void:
	var home := forge.xf
	for turn: float in [0.0, PI]:
		forge.xf = home * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		forge.paint(Forge.Layer.CONCRETE, STONE.darkened(0.12)).ambient(0.6, 1.0)
		forge.box(Vector3(9.5, 1.0, 62.3), Vector3(10.6, 1.3, 0.5), "b")
		forge.box(Vector3(9.5, 1.7, 62.3), Vector3(11.0, 0.14, 0.7), "")
		forge.xf = forge.xf * Transform3D(Basis.IDENTITY, Vector3(9.5, 0.78, 62.56))
		forge.paint(Forge.Layer.SMOOTH, Color(0.20, 0.14, 0.08), Forge.Mode.METAL, 200, 90).ambient(1.0)
		Letras.write(forge, "PLAZA SAN JACINTO", 0.62, 0.09)
	forge.xf = home
