extends RefCounted
## Mobiliario de banqueta. El frente mira a +Z y el origen queda al piso.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")
const Solidos := preload("res://scripts/corridor/props/solidos.gd")

const FIERRO := Color(0.11, 0.13, 0.12)
const VERDE := Color(0.08, 0.24, 0.17)


static func _metal(forge: Forge, color: Color, brillo: int = 150) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 70, brillo).ambient(0.65, 1.0)


## Banca de plaza: dos costados de fierro y duelas de madera. 1.7 m.
static func banca(forge: Forge, lod: int) -> void:
	var madera := Color(0.46, 0.29, 0.17)
	if lod > 0:
		forge.paint(Forge.Layer.SMOOTH, madera).ambient(0.6, 1.0)
		forge.box(Vector3(0.0, 0.42, 0.05), Vector3(1.7, 0.08, 0.44), "")
		forge.beam(Vector3(-0.85, 0.68, -0.24), Vector3(0.85, 0.68, -0.24), 0.04, 0.34)
		return
	_metal(forge, FIERRO)
	for x: float in [-0.74, 0.74]:
		Hojas.vara(forge, PackedVector3Array([Vector3(x, 0.0, -0.30), Vector3(x, 0.40, -0.16), Vector3(x, 0.92, -0.32)]), PackedFloat32Array([0.035, 0.03, 0.022]), 4)
		Hojas.vara(forge, PackedVector3Array([Vector3(x, 0.0, 0.28), Vector3(x, 0.36, 0.20), Vector3(x, 0.62, 0.26), Vector3(x, 0.64, -0.22)]),
			PackedFloat32Array([0.035, 0.03, 0.022, 0.022]), 4)
	forge.paint(Forge.Layer.SMOOTH, madera).ambient(0.7, 1.0)
	for z: float in [-0.06, 0.15]:
		forge.box(Vector3(0.0, 0.42, z), Vector3(1.7, 0.045, 0.19), "b")
	forge.beam(Vector3(-0.85, 0.72, -0.235), Vector3(0.85, 0.72, -0.235), 0.035, 0.26, Vector3(0.0, 0.95, -0.3))


## Bote de basura de lámina con tapa de domo y boca al frente.
static func bote(forge: Forge, lod: int) -> void:
	_metal(forge, VERDE)
	if lod > 0:
		forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.27, 0.8), Vector2(0.0, 1.05)]), 4)
		return
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.21, 0.08), Vector2(0.26, 0.78)]), 8)
	_metal(forge, FIERRO)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.285, 0.76), Vector2(0.285, 0.83), Vector2(0.22, 0.98), Vector2(0.0, 1.08)]), 8)
	forge.paint(Forge.Layer.SMOOTH, Color(0.03, 0.03, 0.03)).ambient(1.0)
	forge.quad(Vector3(-0.13, 0.62, 0.262), Vector3(0.13, 0.62, 0.262), Vector3(0.13, 0.74, 0.272), Vector3(-0.13, 0.74, 0.272))


## Buzón de lomo redondo sobre cuatro patas, sin escudo de ninguna empresa.
static func buzon(forge: Forge, lod: int) -> void:
	_metal(forge, Color(0.10, 0.20, 0.42))
	var lomo := PackedVector2Array([Vector2(0.27, 0.98), Vector2(0.27, 0.16), Vector2(-0.27, 0.16), Vector2(-0.27, 0.98)])
	if lod == 0:
		lomo.append_array([Vector2(-0.21, 1.14), Vector2(-0.08, 1.24), Vector2(0.08, 1.24), Vector2(0.21, 1.14)])
	Solidos.perfil(forge, lomo, -0.26, 0.26)
	if lod > 0:
		return
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.22, 0.22]:
			forge.box(Vector3(x, 0.08, z), Vector3(0.05, 0.16, 0.05), "tb")
	_metal(forge, Color(0.16, 0.28, 0.52))
	forge.beam(Vector3(-0.2, 1.05, 0.262), Vector3(0.2, 1.05, 0.262), 0.05, 0.06)
	forge.paint(Forge.Layer.SMOOTH, Color(0.92, 0.91, 0.86)).ambient(1.0)
	forge.quad(Vector3(-0.15, 0.62, 0.274), Vector3(0.15, 0.62, 0.274), Vector3(0.15, 0.84, 0.274), Vector3(-0.15, 0.84, 0.274))


## Puesto de periódicos: caseta de lámina, repisa inclinada con revistas y visera.
static func puesto_periodicos(forge: Forge, lod: int) -> void:
	_metal(forge, VERDE)
	forge.box(Vector3(0.0, 1.05, -0.35), Vector3(2.3, 2.1, 0.7), "bt" if lod == 0 else "b")
	forge.beam(Vector3(0.0, 2.22, -0.80), Vector3(0.0, 2.12, 0.62), 2.6, 0.07)
	if lod > 0:
		return
	for x: float in [-1.12, 1.12]:
		forge.box(Vector3(x, 1.05, 0.12), Vector3(0.05, 2.1, 0.24), "tb")
	forge.box(Vector3(0.0, 0.36, 0.22), Vector3(2.2, 0.72, 0.44), "bn")
	_revistas(forge)
	_metal(forge, Color(0.74, 0.60, 0.16))
	forge.beam(Vector3(-1.3, 2.05, 0.63), Vector3(1.3, 2.05, 0.63), 0.03, 0.24)


## Portadas de color liso: tres hileras, la de abajo recostada en la repisa.
static func _revistas(forge: Forge) -> void:
	const TONOS: Array[Color] = [Color(0.80, 0.20, 0.15), Color(0.92, 0.88, 0.80), Color(0.16, 0.36, 0.62), Color(0.90, 0.66, 0.14), Color(0.22, 0.48, 0.32), Color(0.62, 0.24, 0.46)]
	forge.ambient(0.9, 1.0)
	for row: int in 3:
		var tumbado := row == 0
		for i: int in 6:
			var x := -0.90 + i * 0.36
			var y := 0.76 if tumbado else 0.72 + row * 0.42
			var z := 0.40 if tumbado else 0.012
			var alto := Vector3(0.0, 0.14, -0.32) if tumbado else Vector3(0.0, 0.35, 0.0)
			forge.paint(Forge.Layer.SMOOTH, TONOS[(i * 5 + row * 2) % 6])
			var a := Vector3(x - 0.14, y, z)
			forge.quad(a, a + Vector3.RIGHT * 0.28, a + Vector3.RIGHT * 0.28 + alto, a + alto)


## Parada de camión: techo curvo sobre cuatro postes, vidrio atrás, banca y cartel.
static func parada_camion(forge: Forge, lod: int) -> void:
	_metal(forge, Color(0.20, 0.24, 0.28))
	Solidos.perfil(forge, PackedVector2Array([Vector2(0.95, 2.52), Vector2(0.95, 2.44), Vector2(-0.6, 2.36), Vector2(-0.6, 2.44), Vector2(0.1, 2.60)]), -2.0, 2.0)
	for x: float in [-1.85, 1.85]:
		for z: float in [-0.5, 0.55]:
			Hojas.vara(forge, PackedVector3Array([Vector3(x, 0.0, z), Vector3(x, 2.42, z)]), PackedFloat32Array([0.045, 0.045]), 4 if lod == 0 else 3)
	forge.paint(Forge.Layer.SMOOTH, Color(0.40, 0.52, 0.56), Forge.Mode.GLASS, 0, 0).ambient(1.0)
	forge.box(Vector3(0.0, 1.25, -0.5), Vector3(3.6, 1.7, 0.02), "tbew")
	if lod > 0:
		return
	_metal(forge, Color(0.55, 0.57, 0.58))
	forge.box(Vector3(-0.45, 0.45, -0.22), Vector3(2.3, 0.05, 0.36), "")
	for x: float in [-1.4, 0.5]:
		forge.box(Vector3(x, 0.21, -0.22), Vector3(0.06, 0.43, 0.28), "tb")
	forge.box(Vector3(1.85, 1.2, 0.02), Vector3(0.14, 1.8, 0.9), "b")
	for lado: float in [1.0, -1.0]:
		_cartel(forge, lado)


## Cartel de los dos lados del mueble de la derecha, con luz de noche: un sol sobre dunas.
static func _cartel(forge: Forge, lado: float) -> void:
	var x := 1.85 + lado * 0.075
	var z := 0.38 * lado
	const FRANJAS: Array[Color] = [Color(0.80, 0.42, 0.20), Color(0.93, 0.70, 0.36), Color(0.42, 0.62, 0.70)]
	for i: int in 3:
		var y0 := 0.42 + i * 0.52
		forge.paint(Forge.Layer.SMOOTH, FRANJAS[i], Forge.Mode.NEON, 0, 12).ambient(1.0)
		forge.quad(Vector3(x, y0, 0.02 + z), Vector3(x, y0, 0.02 - z), Vector3(x, y0 + 0.52, 0.02 - z), Vector3(x, y0 + 0.52, 0.02 + z))
