extends RefCounted
## Tejabán del comedor: lámina sobre morillos de madera, mesas de cantina y asador.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")

const DEEP := 4.1
const WOOD := Color(0.46, 0.31, 0.20)


## `at` es el pie del muro al centro del frente, a nivel del andador.
static func build(forge: Forge, at: Vector3, wide: float) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis.IDENTITY, at)
	_roof(forge, wide)
	for i: int in 6:
		var x := lerpf(-wide * 0.5 + 0.4, wide * 0.5 - 0.4, i / 5.0)
		_post(forge, Vector3(x, 0.0, DEEP - 0.35))
	for x: float in [-9.2, -5.6, 5.6, 9.2]:
		_table(forge, Vector3(x, 0.0, 2.1))
	_grill(forge, Vector3(wide * 0.5 + 0.9, 0.0, 1.2))
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.78, 0.45), Forge.Mode.LAMP, 0, 120).ambient(1.0, 1.0)
	for x: float in [-7.4, -2.4, 2.4, 7.4]:
		forge.lathe(Vector3(x, 2.42, 2.1), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.09, 0.06), Vector2(0.05, 0.16)]), 7)
	forge.xf = home


static func _roof(forge: Forge, wide: float) -> void:
	var low := 2.72
	var high := 3.5
	var half := wide * 0.5 + 0.35
	forge.paint(Forge.Layer.CORRUGATED, Color(0.74, 0.44, 0.31)).ambient(0.9, 1.0)
	forge.quad(Vector3(-half, low, DEEP + 0.3), Vector3(half, low, DEEP + 0.3), Vector3(half, high, 0.0), Vector3(-half, high, 0.0))
	forge.ambient(0.7, 0.7)
	forge.quad(Vector3(half, low - 0.02, DEEP + 0.3), Vector3(-half, low - 0.02, DEEP + 0.3), Vector3(-half, high - 0.02, 0.0), Vector3(half, high - 0.02, 0.0))
	forge.paint(Forge.Layer.SMOOTH, WOOD).ambient(0.7, 1.0)
	for i: int in 17:
		var x := lerpf(-half + 0.2, half - 0.2, i / 16.0)
		forge.beam(Vector3(x, high - 0.1, 0.0), Vector3(x, low - 0.08, DEEP + 0.22), 0.09, 0.13)
	forge.beam(Vector3(-half, low - 0.05, DEEP - 0.35), Vector3(half, low - 0.05, DEEP - 0.35), 0.18, 0.2)


## Morillo con base de concreto, zapata y tornapuntas.
static func _post(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.5, 1.0)
	forge.lathe(at, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.19, 0.34), Vector2(0.0, 0.36)]), 8)
	forge.paint(Forge.Layer.SMOOTH, WOOD).ambient(0.6, 1.0)
	forge.lathe(at, PackedVector2Array([Vector2(0.12, 0.34), Vector2(0.1, 2.5)]), 9)
	forge.box(at + Vector3(0.0, 2.46, 0.0), Vector3(0.9, 0.14, 0.16), "")
	for side: float in [-1.0, 1.0]:
		forge.beam(at + Vector3(0.0, 1.85, 0.0), at + Vector3(side * 0.42, 2.42, 0.0), 0.08, 0.08)


static func _table(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.72, 0.16, 0.12), Forge.Mode.PAINT).ambient(0.7, 1.0)
	forge.box(at + Vector3(0.0, 0.76, 0.0), Vector3(1.9, 0.05, 0.85), "")
	forge.paint(Forge.Layer.SMOOTH, WOOD)
	for side: float in [-1.0, 1.0]:
		forge.box(at + Vector3(0.0, 0.45, side * 0.78), Vector3(1.9, 0.05, 0.3), "")
		forge.paint(Forge.Layer.SMOOTH, Color(0.12, 0.12, 0.13), Forge.Mode.METAL, 180, 130).ambient(0.5, 1.0)
		forge.beam(at + Vector3(side * 0.7, 0.0, 0.42), at + Vector3(side * 0.7, 0.74, -0.2), 0.05, 0.05)
		forge.beam(at + Vector3(side * 0.7, 0.0, -0.42), at + Vector3(side * 0.7, 0.74, 0.2), 0.05, 0.05)
		forge.beam(at + Vector3(side * 0.7, 0.42, -0.85), at + Vector3(side * 0.7, 0.42, 0.85), 0.05, 0.05)
		forge.paint(Forge.Layer.SMOOTH, WOOD).ambient(0.7, 1.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.86, 0.72, 0.30), Forge.Mode.PAINT)
	forge.lathe(at + Vector3(0.1, 0.785, 0.1), PackedVector2Array([Vector2(0.04, 0.0), Vector2(0.045, 0.13), Vector2(0.0, 0.16)]), 7)


## Asador de medio tambo con chimenea, como los de carretera.
static func _grill(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.13, 0.12, 0.12), Forge.Mode.METAL, 140, 170).ambient(0.5, 1.0)
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.BACK, PI * 0.5), at + Vector3(0.55, 0.85, 0.0))
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.3, 1.1), Vector2(0.0, 1.1)]), 14)
	forge.xf = home
	for x: float in [-0.45, 0.45]:
		for z: float in [-0.25, 0.25]:
			forge.beam(at + Vector3(x, 0.0, z * 1.2), at + Vector3(x, 0.75, z), 0.05, 0.05)
	Kit.tube(forge, at + Vector3(0.35, 1.05, 0.0), at + Vector3(0.35, 2.1, 0.0), 0.06, 8)


## Puerta doble de madera pintada con marco y vidrios.
static func door(forge: Forge, at: Vector3, tint: Color) -> void:
	forge.paint(Forge.Layer.SMOOTH, tint, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.box(at + Vector3(0.0, 1.17, 0.04), Vector3(2.1, 2.34, 0.08), "bn")
	forge.paint(Forge.Layer.SMOOTH, WOOD)
	for side: float in [-1.0, 1.0]:
		forge.box(at + Vector3(side * 0.44, 1.08, 0.09), Vector3(0.84, 2.12, 0.05), "bn")
		forge.paint(Forge.Layer.SMOOTH, Color(0.45, 0.52, 0.52), Forge.Mode.GLASS, 70, 255)
		forge.box(at + Vector3(side * 0.44, 1.5, 0.118), Vector3(0.56, 0.95, 0.01), "bntwe")
		forge.paint(Forge.Layer.SMOOTH, WOOD.darkened(0.25))
		forge.box(at + Vector3(side * 0.44, 0.5, 0.12), Vector3(0.56, 0.55, 0.02), "n")
		forge.paint(Forge.Layer.SMOOTH, WOOD)


static func chimney(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.BRICK_RED, Color(0.86, 0.80, 0.76)).ambient(0.6, 1.0)
	forge.box(at + Vector3(0.0, 0.9, 0.0), Vector3(0.9, 1.8, 0.7))
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED)
	forge.box(at + Vector3(0.0, 1.86, 0.0), Vector3(1.1, 0.12, 0.9), "")
