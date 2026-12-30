extends RefCounted
## Edificio administrativo de dos niveles junto a los carriles: vanos hundidos,
## acceso con pórtico, quiebrasoles, cornisa y equipos en azotea.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")

const CENTER := Vector3(42.5, 0.15, 0.0)
const SIZE := Vector2(25.0, 20.0)
const FLOOR_H := 4.2
const TOP := 9.4


static func build(forge: Forge, layer: Forge.Layer, color: Color, trim: Color) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis.IDENTITY, CENTER)
	var middle := forge.xf
	var faces := Vanos.new(forge, layer, color, 11)
	faces.lit = 0.7
	for i in 4:
		var wide := SIZE.x if i % 2 == 0 else SIZE.y
		var out := (SIZE.y if i % 2 == 0 else SIZE.x) * 0.5
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		forge.xf = Vanos.face(middle, turn * Vector3(0.0, 0.0, out), i * PI * 0.5)
		_facade(faces, wide, trim, i == 0 or i == 3)
	forge.xf = middle
	_apron(forge)
	_roof(forge, layer, color, trim)
	_portico(forge, trim, SIZE.y * 0.5)
	_walkway(forge, trim)
	forge.xf = home


static func far(forge: Forge, layer: Forge.Layer, color: Color) -> void:
	forge.ambient(0.7, 1.0)
	Vanos.block(forge, layer, color, 30, 150, CENTER + Vector3(0.0, TOP * 0.5, 0.0), Vector3(SIZE.x, TOP, SIZE.y))


static func boxes() -> PackedFloat32Array:
	return PackedFloat32Array([
		CENTER.x, CENTER.y + TOP * 0.5, 0.0, SIZE.x, TOP, SIZE.y, 0.0,
		CENTER.x, CENTER.y + 0.05, SIZE.y * 0.5 + 1.8, 9.0, 0.1, 3.6, 0.0,
	])


## Un paño completo: zócalo, ventanas de ambos niveles, faja y quiebrasoles.
static func _facade(faces: Vanos, wide: float, trim: Color, entrance: bool) -> void:
	var forge := faces.forge
	var half := wide * 0.5
	var count := int(wide / 2.9)
	var step := wide / count
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	for i in count:
		var x := -half + step * (i + 0.5)
		high.append_array([x, step - 0.9])
		if not entrance or absf(x) > 3.4:
			low.append_array([x, 1.5])
	faces.depth = 0.35
	if entrance:
		_ground_with_door(faces, half, low)
	else:
		faces.row(-half, half, 0.5, FLOOR_H, low, 1.1, 3.2)
	faces.row(-half, half, FLOOR_H, TOP - 0.9, high, 5.1, 7.3)
	forge.paint(Forge.Layer.CONCRETE, Color(0.70, 0.67, 0.62)).ambient(0.5, 0.9)
	forge.box(Vector3(0.0, 0.25, 0.05), Vector3(wide + 0.3, 0.5, 0.2), "nb")
	forge.paint(Forge.Layer.SMOOTH, trim).ambient(0.8, 1.0)
	forge.box(Vector3(0.0, FLOOR_H + 0.1, 0.05), Vector3(wide + 0.24, 0.32, 0.18), "n")
	for i in count:
		# Quiebrasol: visera y dos costillas que sombrean la ventana del poniente.
		var x := high[i * 2]
		var w := high[i * 2 + 1]
		forge.box(Vector3(x, 7.38, 0.35), Vector3(w + 0.3, 0.12, 0.7), "n")
		for end: float in [-0.5, 0.5]:
			forge.box(Vector3(x + end * (w + 0.18), 6.2, 0.2), Vector3(0.1, 2.24, 0.4), "nbt")


static func _ground_with_door(faces: Vanos, half: float, low: PackedFloat32Array) -> void:
	faces.row(-half, -3.0, 0.5, FLOOR_H, low.slice(0, low.size() / 2), 1.1, 3.2)
	faces.row(3.0, half, 0.5, FLOOR_H, low.slice(low.size() / 2), 1.1, 3.2)
	faces.depth = 0.8
	faces.row(-3.0, 3.0, 0.0, FLOOR_H, PackedFloat32Array([0.0, 5.0]), 0.0, 3.2)
	faces.forge.paint(Forge.Layer.SMOOTH, Color(0.25, 0.26, 0.28), Forge.Mode.METAL, 180, 110)
	faces.bars(-2.5, 2.5, 0.0, 3.2, 4, 1, 0.09)
	faces.wall(-2.5, 2.3, 2.5, 2.42, -0.75)
	faces.depth = 0.35


## Patio de concreto con cajones de estacionamiento frente al acceso.
static func _apron(forge: Forge) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.88, 0.86, 0.82)).ambient(1.0)
	forge.box(Vector3(-1.0, 0.02, 0.0), Vector3(31.0, 0.04, 68.0), "b")
	forge.paint(Forge.Layer.CONCRETE, Color(0.92, 0.90, 0.86), Forge.Mode.PAINT)
	for i in 9:
		forge.box(Vector3(-10.0 + i * 2.7, 0.046, 27.0), Vector3(0.12, 0.012, 5.2), "bnswe")
	forge.paint(Forge.Layer.CONCRETE, Color(0.80, 0.78, 0.74)).ambient(0.55, 1.0)
	for i in 8:
		forge.box(Vector3(-8.65 + i * 2.7, 0.1, 29.9), Vector3(1.8, 0.14, 0.2))


static func _roof(forge: Forge, layer: Forge.Layer, color: Color, trim: Color) -> void:
	var y := TOP - 0.9
	forge.paint(Forge.Layer.CONCRETE, Color(0.78, 0.76, 0.72)).ambient(0.7, 0.7)
	forge.box(Vector3(0.0, y - 0.05, 0.0), Vector3(SIZE.x, 0.1, SIZE.y), "bnswe")
	for side: float in [-1.0, 1.0]:
		forge.paint(layer, color).ambient(0.9, 1.0)
		forge.box(Vector3(0.0, y + 0.4, side * (SIZE.y * 0.5 - 0.12)), Vector3(SIZE.x, 0.8, 0.24), "bt")
		forge.box(Vector3(side * (SIZE.x * 0.5 - 0.12), y + 0.4, 0.0), Vector3(0.24, 0.8, SIZE.y), "bt")
		forge.paint(Forge.Layer.SMOOTH, trim).ambient(0.8, 1.0)
		forge.box(Vector3(0.0, y + 0.85, side * (SIZE.y * 0.5 + 0.02)), Vector3(SIZE.x + 0.5, 0.18, 0.46), "")
		forge.box(Vector3(side * (SIZE.x * 0.5 + 0.02), y + 0.851, 0.0), Vector3(0.46, 0.18, SIZE.y + 0.42), "")
	for x: float in [-7.0, -1.5, 6.0]:
		forge.paint(Forge.Layer.CORRUGATED, Color(0.72, 0.73, 0.74)).ambient(0.5, 1.0)
		forge.box(Vector3(x, y + 0.75, -2.5), Vector3(2.6, 1.3, 1.9))
		forge.paint(Forge.Layer.SMOOTH, Color(0.12, 0.12, 0.13)).ambient(0.9)
		forge.lathe(Vector3(x, y + 1.4, -2.5), PackedVector2Array([Vector2(0.7, 0.0), Vector2(0.7, 0.12), Vector2(0.0, 0.05)]), 10)


## Pórtico del acceso público: losa delgada sobre cuatro columnas redondas.
static func _portico(forge: Forge, trim: Color, front: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.85, 0.83, 0.78)).ambient(0.6, 1.0)
	forge.box(Vector3(0.0, 0.05, front + 1.8), Vector3(9.0, 0.1, 3.6), "bn")
	var shaft := PackedVector2Array([Vector2(0.26, 0.0), Vector2(0.26, 0.12), Vector2(0.17, 0.2), Vector2(0.17, 3.5)])
	for x: float in [-3.9, -1.7, 1.7, 3.9]:
		forge.ambient(0.5, 1.0)
		forge.lathe(Vector3(x, 0.1, front + 3.1), shaft, 10)
	forge.paint(Forge.Layer.SMOOTH, trim).ambient(0.75, 1.0)
	forge.box(Vector3(0.0, 3.78, front + 1.85), Vector3(9.6, 0.36, 3.9), "n")
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.9, 0.72), Forge.Mode.LAMP, 0, 55).ambient(1.0)
	forge.box(Vector3(0.0, 3.59, front + 1.8), Vector3(7.0, 0.01, 0.4), "tnswe")


## Andador techado que une las isletas con el edificio.
static func _walkway(forge: Forge, trim: Color) -> void:
	var from := -SIZE.x * 0.5
	for z: float in [-7.0, -4.6]:
		for x: float in [from - 3.6, from - 1.0]:
			forge.paint(Forge.Layer.SMOOTH, Color(0.55, 0.57, 0.58), Forge.Mode.METAL, 200, 100).ambient(0.55, 1.0)
			forge.box(Vector3(x, 1.5, z), Vector3(0.12, 3.0, 0.12), "bt")
	forge.paint(Forge.Layer.SMOOTH, trim).ambient(0.7, 1.0)
	forge.box(Vector3(from - 2.0, 3.08, -5.8), Vector3(4.2, 0.18, 3.2), "e")
