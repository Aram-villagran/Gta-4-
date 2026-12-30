extends RefCounted
## Las dos aduanas del cruce. Comparten carriles, casetas y edificio, y cada una
## tiene su marquesina: pliegues blancos sobre árboles de acero en México, ala
## curva sobre pilares de ladrillo del lado estadounidense. Sin escudos oficiales.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")
const Kit := preload("res://scripts/corridor/pieces/aduana_kit.gd")
const Edificio := preload("res://scripts/corridor/pieces/aduana_edificio.gd")
const Techos := preload("res://scripts/corridor/pieces/aduana_marquesinas.gd")

const GREEN := Color(0.02, 0.30, 0.16)
const NAVY := Color(0.04, 0.13, 0.42)
const WHITE := Color(0.95, 0.94, 0.90)
const COLUMN_Z := 7.4


static func build_mexico(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	if lod > 0:
		Techos.folded(forge, lod)
		_far(forge, Forge.Layer.STUCCO, WHITE, GREEN, lod)
		for side: float in ([-1.0, 1.0] if lod == 1 else []):
			_text(forge, "MÉXICO", Vector3(0.0, 8.95, side * 8.6), side, 2.5, 0.42, 0.0, Color(0.90, 0.02, 0.22), 14)
		return
	Kit.build(forge, GREEN)
	Kit.gates(forge)
	Techos.folded(forge, lod)
	_signals(forge, 6.35, 9.0, 8.17)
	Edificio.build(forge, Forge.Layer.STUCCO, Color(0.97, 0.93, 0.86), Color(0.45, 0.16, 0.10))
	for side: float in [-1.0, 1.0]:
		_text(forge, "MÉXICO", Vector3(0.0, 8.95, side * 8.6), side, 2.5, 0.42, 0.35, Color(0.90, 0.02, 0.22), 14)
		_text(forge, "ADUANA MÉXICO", Vector3(0.0, 6.85, side * 9.93), side, 0.72, 0.12, 0.0, Color(1.0, 0.97, 0.9), 26)
	_flag(forge, Vector3(28.2, 0.0, 14.0), [Color(0.0, 0.33, 0.18), WHITE, Color(0.72, 0.03, 0.08)], false)
	forge.ambient(1.0)


static func build_cbp(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	if lod > 0:
		Techos.wing(forge, lod)
		_far(forge, Forge.Layer.BRICK_TAN, Color(1.0, 0.95, 0.88), NAVY, lod)
		for side: float in ([-1.0, 1.0] if lod == 1 else []):
			_text(forge, "UNITED STATES", Vector3(0.0, 7.36, side * 10.27), side, 0.95, 0.16, 0.0, WHITE, 26)
		return
	Kit.build(forge, NAVY)
	Kit.gates(forge)
	Techos.wing(forge, lod)
	_signals(forge, 6.1, 10.0, 6.6)
	Edificio.build(forge, Forge.Layer.BRICK_TAN, Color(1.0, 0.95, 0.88), NAVY)
	for side: float in [-1.0, 1.0]:
		_text(forge, "UNITED STATES", Vector3(0.0, 7.36, side * 10.27), side, 0.95, 0.16, 0.0, WHITE, 26)
		_text(forge, "U.S. CUSTOMS AND BORDER PROTECTION", Vector3(0.0, 6.72, side * 10.27), side, 0.46, 0.075, 0.0, WHITE, 26)
	var stripes: Array[Color] = []
	for i in 13:
		stripes.append(Color(0.70, 0.03, 0.09) if i % 2 == 0 else WHITE)
	_flag(forge, Vector3(28.2, 0.0, 14.0), stripes, true)
	forge.ambient(1.0)


static func build_mexico_boxes() -> PackedFloat32Array:
	return _boxes(0.6)


static func build_cbp_boxes() -> PackedFloat32Array:
	return _boxes(0.95)


static func _boxes(column: float) -> PackedFloat32Array:
	var out := Kit.boxes(Edificio.boxes())
	for island in Kit.ISLANDS:
		for side: float in ([1.0] if island.x == 0.0 else [-1.0, 1.0]):
			for z: float in [-COLUMN_Z, COLUMN_Z]:
				out.append_array([side * island.x, 3.2, z, column, 6.4, column, 0.0])
	out.append_array([0.0, 7.4, 0.0, 52.0, 1.8, 19.0, 0.0])
	return out


## Un semáforo por carril mirando al tráfico que llega: x > 0 viene desde +Z.
static func _signals(forge: Forge, y: float, z: float, roof: float) -> void:
	for side: float in [-1.0, 1.0]:
		for i in Kit.LANES.size():
			var at := Vector3(side * Kit.LANES[i], y, side * z)
			forge.paint(Forge.Layer.SMOOTH, Color(0.2, 0.2, 0.22)).ambient(0.9)
			for x: float in [-0.6, 0.6]:
				forge.box(at + Vector3(x, (roof - y) * 0.5, 0.0), Vector3(0.08, roof - y, 0.08), "bt")
			Kit.signal_head(forge, at, side, i != 3, str(i + 1))


static func _text(forge: Forge, text: String, at: Vector3, side: float, height: float, stroke: float, depth: float, color: Color, glow: int) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), at)
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.LAMP, 0, glow).ambient(0.8, 1.0)
	if depth > 0.0:
		Letras.solid(forge, text, height, stroke, depth)
	else:
		Letras.write(forge, text, height, stroke)
	forge.xf = home


## Asta con bandera ondeando: franjas verticales (México) u horizontales con cantón.
static func _flag(forge: Forge, at: Vector3, bands: Array[Color], lying: bool) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.85, 0.86, 0.87), Forge.Mode.METAL, 160, 90).ambient(0.6, 1.0)
	var pole := PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.5, 0.4), Vector2(0.14, 0.42), Vector2(0.07, 15.0), Vector2(0.0, 15.1)])
	forge.lathe(at, pole, 10)
	var steps := 5 if lying else 6
	for i in steps:
		var a := float(i) / steps
		var b := float(i + 1) / steps
		if not lying:
			forge.paint(Forge.Layer.SMOOTH, bands[i / 2])
			_cloth(forge, at, a, b, 0.0, 1.0, 0.0)
			continue
		for k in bands.size():
			forge.paint(Forge.Layer.SMOOTH, bands[k])
			_cloth(forge, at, a, b, 1.0 - float(k + 1) / bands.size(), 1.0 - float(k) / bands.size(), 0.0)
		if i < 2:
			forge.paint(Forge.Layer.SMOOTH, NAVY)
			_cloth(forge, at, a, b, 0.46, 1.0, 0.012)


static func _cloth(forge: Forge, at: Vector3, u0: float, u1: float, v0: float, v1: float, lift: float) -> void:
	var a := at + Vector3(0.08 + u0 * 4.6, 12.0, sin(u0 * 7.0) * 0.28 * u0 - u0 * 0.3)
	var b := at + Vector3(0.08 + u1 * 4.6, 12.0, sin(u1 * 7.0) * 0.28 * u1 - u1 * 0.3)
	var low := Vector3(0.0, v0 * 2.7, 0.0)
	var high := Vector3(0.0, v1 * 2.7, 0.0)
	var out := Vector3(0.0, 0.0, lift)
	forge.quad(a + low + out, b + low + out, b + high + out, a + high + out)
	forge.quad(b + low - out, a + low - out, a + high - out, b + high - out)


static func _far(forge: Forge, layer: Forge.Layer, color: Color, trim: Color, lod: int) -> void:
	Edificio.far(forge, layer, color)
	if lod == 2:
		forge.paint(Forge.Layer.CONCRETE, Color(0.8, 0.78, 0.74)).ambient(0.6, 1.0)
		for x: float in [-20.0, 0.0, 20.0]:
			forge.box(Vector3(x, 3.4, 0.0), Vector3(1.4, 6.8, 4.0), "bt")
		return
	for island in Kit.ISLANDS:
		for side: float in ([1.0] if island.x == 0.0 else [-1.0, 1.0]):
			forge.paint(Forge.Layer.CONCRETE, Color(0.8, 0.78, 0.74)).ambient(0.6, 1.0)
			for z: float in [-COLUMN_Z, COLUMN_Z]:
				forge.box(Vector3(side * island.x, 3.2, z), Vector3(0.6, 6.6, 0.6), "bt")
			forge.paint(Forge.Layer.SMOOTH, trim)
			forge.box(Vector3(side * island.x, 1.4, -side * 1.5), Vector3(1.6, 2.6, 2.8))
