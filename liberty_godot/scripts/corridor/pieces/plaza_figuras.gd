extends RefCounted
## Mobiliario mayor de la Plaza de Armas: fuente de dos tazas, estatua de bronce sobre
## pedestal y banca de hierro. Cada pieza nace en el origen del marco actual.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")

const GROUND := 0.17
const BRONZE := Color(0.30, 0.24, 0.15)
const WATER := Color(0.20, 0.36, 0.38)


static func fountain(forge: Forge) -> void:
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(3.9, GROUND), Vector2(3.9, 0.32), Vector2(3.3, 0.32), Vector2(3.18, 0.4), Vector2(3.18, 0.72), Vector2(3.36, 0.8), Vector2(3.36, 0.92), Vector2(2.9, 0.92)]))
	forge.ambient(0.45, 0.9)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(2.9, 0.92), Vector2(2.9, 0.6)]))
	forge.ambient(0.6, 1.0)
	Kit.turned(forge, Vector3.ZERO, PackedVector2Array([Vector2(0.62, 0.6), Vector2(0.6, 0.95), Vector2(0.3, 1.05), Vector2(0.24, 1.45), Vector2(0.4, 1.62), Vector2(1.3, 1.95), Vector2(1.36, 2.06), Vector2(1.22, 2.06), Vector2(0.9, 1.94)]), 12)
	Kit.turned(forge, Vector3.ZERO, PackedVector2Array([Vector2(0.24, 1.94), Vector2(0.15, 2.4), Vector2(0.2, 2.62), Vector2(0.66, 2.82), Vector2(0.7, 2.92), Vector2(0.58, 2.92), Vector2(0.4, 2.84)]), 10)
	Kit.turned(forge, Vector3.ZERO, PackedVector2Array([Vector2(0.12, 2.84), Vector2(0.1, 3.15), Vector2(0.2, 3.3), Vector2(0.14, 3.5), Vector2(0.0, 3.68)]), 8)
	_water(forge)


static func _water(forge: Forge) -> void:
	forge.paint(Kit.L.SMOOTH, WATER, Kit.M.METAL, 40, 12)
	forge.ambient(0.9, 0.9)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(2.92, 0.76), Vector2(0, 0.76)]))
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(1.2, 2.02), Vector2(0.1, 2.02)]), 10)
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(0.58, 2.89), Vector2(0.05, 2.89)]), 8)
	# Hilos que rebosan de cada taza: solera traslúcida no hay, van claros y muy angostos.
	forge.paint(Kit.L.SMOOTH, Color(0.72, 0.82, 0.86), Kit.M.METAL, 0, 20)
	for i in 16:
		var angle := TAU * (i + 0.5) / 8.0
		var out := Vector3(cos(angle), 0, -sin(angle))
		var side := Vector3(-out.z, 0, out.x) * 0.018
		var high := out * (1.37 if i < 8 else 0.71) + Vector3(0, 2.05 if i < 8 else 2.91, 0)
		var low := out * (1.62 if i < 8 else 0.9) + Vector3(0, 0.76 if i < 8 else 2.02, 0)
		forge.quad(low + side, low - side, high - side, high + side)
		forge.quad(low - side, low + side, high + side, high - side)


## Fundador de la villa en bronce, señalando el lugar de la fundación. Mira hacia +Z.
static func statue(forge: Forge) -> void:
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	Kit.moulding(forge, Vector2.ZERO, Vector2(1.0, 1.0), PackedVector2Array([Vector2(0.9, GROUND), Vector2(0.9, 0.32), Vector2(0.55, 0.32), Vector2(0.55, 0.47), Vector2(0.2, 0.47), Vector2(0.12, 0.75), Vector2(0, 0.82), Vector2(0, 2.3), Vector2(0.16, 2.42), Vector2(0.16, 2.58), Vector2(-1.0, 2.6)]))
	forge.paint(Kit.L.SMOOTH, BRONZE, Kit.M.METAL, 170, 95)
	forge.ambient(0.8, 1.0)
	for x: float in [-1.0, 1.0]:
		forge.box(Vector3(0, 1.55, x * 1.01), Vector3(1.3, 0.8, 0.04), "")
	var frame := forge.xf
	forge.xf = frame * Transform3D(Basis.IDENTITY, Vector3(0, 2.6, 0))
	_founder(forge)
	forge.xf = frame


static func _founder(forge: Forge) -> void:
	forge.ambient(0.6, 1.0)
	forge.box(Vector3(0, 0.05, 0), Vector3(1.0, 0.1, 1.0))
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * 0.17, 0.1, side * 0.13)
		Kit.turned(forge, foot, PackedVector2Array([Vector2(0.11, 0), Vector2(0.09, 0.2), Vector2(0.14, 0.5), Vector2(0.11, 0.66), Vector2(0.17, 1.1)]), 6)
		Kit.frustum(forge, foot + Vector3(0, 0, 0.1), Vector2(0.09, 0.22), Vector2(0.07, 0.12), 0.13, true)
	Kit.turned(forge, Vector3(0, 0.1, 0), PackedVector2Array([Vector2(0.5, 0.72), Vector2(0.4, 1.05), Vector2(0.27, 1.38), Vector2(0.35, 1.75), Vector2(0.36, 1.92), Vector2(0.12, 2.06), Vector2(0.1, 2.16)]), 10)
	Kit.turned(forge, Vector3(0, 0.1, 0.02), PackedVector2Array([Vector2(0.06, 2.12), Vector2(0.14, 2.2), Vector2(0.15, 2.34), Vector2(0.1, 2.46)]), 8)
	# Sombrero de tres picos.
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(0.1, 2.5), Vector2(0.42, 2.54), Vector2(0.2, 2.56), Vector2(0.15, 2.72), Vector2(0, 2.76)]), 3, -PI * 0.5)
	var up := Vector3.UP
	forge.beam(Vector3(-0.36, 1.92, 0), Vector3(-0.56, 1.74, 0.34), 0.2, 0.2, up, 0.75)
	forge.beam(Vector3(-0.56, 1.74, 0.34), Vector3(-0.5, 1.62, 0.86), 0.15, 0.15, up, 0.7)
	forge.beam(Vector3(0.36, 1.92, 0), Vector3(0.58, 1.5, -0.06), 0.2, 0.2, up, 0.75)
	forge.beam(Vector3(0.58, 1.5, -0.06), Vector3(0.36, 1.2, 0.22), 0.15, 0.15, up, 0.7)
	forge.beam(Vector3(0.44, 1.32, 0.1), Vector3(0.62, 0.5, -0.5), 0.05, 0.05)


## Banca de hierro con tablillas: 1.8 m, respaldo inclinado, frente a +Z.
static func bench(forge: Forge) -> void:
	forge.paint(Kit.L.SMOOTH, Color(0.09, 0.12, 0.11), Kit.M.METAL, 80, 130)
	forge.ambient(0.5, 1.0)
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(side * 0.82, 0.21, 0.2), Vector3(0.05, 0.42, 0.06), "bt")
		var foot := Vector3(side * 0.82, 0, -0.26)
		var head := Vector3(side * 0.82, 0.88, -0.32)
		var x := Vector3(0.025, 0, 0)
		var z := Vector3(0, 0, 0.03)
		forge.quad(foot - x + z, foot + x + z, head + x + z, head - x + z)
		forge.quad(foot + x - z, foot - x - z, head - x - z, head + x - z)
	forge.paint(Kit.L.SMOOTH, Color(0.16, 0.24, 0.20), Kit.M.METAL, 60, 140)
	for i in 4:
		var z := 0.22 - i * 0.13
		forge.quad(Vector3(-0.9, 0.44, z), Vector3(0.9, 0.44, z), Vector3(0.9, 0.44, z - 0.1), Vector3(-0.9, 0.44, z - 0.1))
	forge.quad(Vector3(-0.9, 0.39, 0.22), Vector3(0.9, 0.39, 0.22), Vector3(0.9, 0.44, 0.22), Vector3(-0.9, 0.44, 0.22))
	for i in 3:
		var low := Vector3(0.9, 0.54 + i * 0.13, -0.22 - i * 0.015)
		var high := low + Vector3(0, 0.1, -0.01)
		forge.quad(Vector3(-0.9, low.y, low.z), low, high, Vector3(-0.9, high.y, high.z))
		forge.quad(low, Vector3(-0.9, low.y, low.z), Vector3(-0.9, high.y, high.z), high)
