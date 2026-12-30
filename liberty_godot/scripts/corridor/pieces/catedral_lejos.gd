extends RefCounted
## Catedral de lejos: `mid` son volúmenes con vanos oscuros (220 a 1200 m) y `far` solo
## la silueta de torres y cúpula, que es lo que asoma sobre el centro desde la carretera.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Towers := preload("res://scripts/corridor/pieces/catedral_torres.gd")

const TOWER := Vector3(11.2, 0, 25.2)
const DARK := Color(0.16, 0.13, 0.12)
const LIME := Color(1.0, 0.93, 0.86)
const CROSSING := -8.0


static func mid(forge: Forge) -> void:
	forge.ambient(0.6, 1.0)
	Kit.wall(forge)
	_masses(forge)
	for side: float in [-1.0, 1.0]:
		_tower(forge, TOWER * Vector3(side, 1, 1))
	_front(forge)
	forge.paint(Kit.L.STUCCO, LIME)
	_roof(forge, Transform3D.IDENTITY, 6.4, 28.0, -30.0)
	_roof(forge, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, CROSSING)), 6.0, 16.0, -16.0)
	Kit.turned(forge, Vector3(0, 24.0, CROSSING), PackedVector2Array([Vector2(6.3, 0), Vector2(5.7, 2.4), Vector2(3.4, 5.4), Vector2(1.2, 6.3), Vector2(1.1, 8.8), Vector2(0.0, 10.4)]), 8)


static func _masses(forge: Forge) -> void:
	forge.box(Vector3(0, 6.0, 9.2), Vector3(28.8, 11.9, 22.4), "bns")
	forge.box(Vector3(0, 8.5, -0.9), Vector3(12.8, 16.2, 58.2), "bs")
	forge.box(Vector3(0, 8.5, CROSSING), Vector3(32.0, 16.2, 12.0))
	forge.box(Vector3(0, 4.7, -21.0), Vector3(24.8, 8.6, 14.0), "bs")
	forge.box(Vector3(0, 17.7, CROSSING), Vector3(13.4, 3.2, 13.4))
	forge.lathe(Vector3(0, 18.8, CROSSING), PackedVector2Array([Vector2(6.0, 0), Vector2(6.0, 5.2), Vector2(6.7, 5.3)]), 8, TAU, PI / 8.0)
	forge.paint(Kit.L.SIDEWALK, Color(0.92, 0.84, 0.78))
	forge.box(Vector3(2.0, 0.05, -15.0), Vector3(79.0, 0.2, 133.0))
	forge.box(Vector3(0, 0.35, 6.0), Vector3(38.0, 0.5, 78.0))
	forge.paint(Kit.L.SMOOTH, DARK)
	forge.ambient(1.0, 1.0)
	for side: float in [-1.0, 1.0]:
		forge.xf = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * 14.45, 0, 9.2))
		for i in 4:
			Kit.panel(forge, Rect2(-9.1 + i * 5.6, 4.8, 1.4, 3.2), 0.0)
	forge.xf = Transform3D.IDENTITY


static func _tower(forge: Forge, center: Vector3) -> void:
	forge.xf = Transform3D(Basis.IDENTITY, center)
	Kit.wall(forge)
	forge.ambient(0.6, 1.0)
	forge.box(Vector3(0, 9.0, 0), Vector3(9.6, 17.2, 9.6), "bt")
	Kit.moulding(forge, Vector2.ZERO, Vector2(4.8, 4.8), PackedVector2Array([Vector2(0.0, 17.4), Vector2(0.8, 18.2), Vector2(0.8, 18.8), Vector2(-4.8, 18.8)]))
	for tier: Array in Towers.TIERS:
		_tier(forge, tier[0], tier[1], tier[2], tier[3])
	Kit.carved(forge)
	forge.ambient(0.85, 1.0)
	Kit.turned(forge, Vector3(0, Towers.CROWN, 0), PackedVector2Array([Vector2(2.7, 0), Vector2(2.45, 1.5), Vector2(1.7, 3.6), Vector2(0.75, 4.3), Vector2(0.8, 6.3), Vector2(0.0, 7.6)]), 6)
	Kit.iron(forge)
	forge.box(Vector3(0, 50.8, 0), Vector3(0.2, 2.4, 0.2), "bt")
	forge.xf = Transform3D.IDENTITY


static func _tier(forge: Forge, y: float, h: float, half: float, radius: float) -> void:
	var frame := forge.xf
	forge.ambient(0.8, 1.0)
	Kit.wall(forge)
	forge.box(Vector3(0, y + h * 0.42, 0), Vector3(half * 2.0, h * 0.84, half * 2.0), "bt")
	Kit.moulding(forge, Vector2.ZERO, Vector2(half, half), PackedVector2Array([Vector2(0.0, y + h * 0.8), Vector2(0.9, y + h * 0.92), Vector2(0.7, y + h), Vector2(-half, y + h)]))
	for side in 4:
		forge.xf = frame * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		forge.paint(Kit.L.SMOOTH, DARK)
		Kit.panel(forge, Rect2(-radius, y + h * 0.12, radius * 2.0, h * 0.4 + radius * 0.8), half + 0.04)
		Kit.carved(forge)
		if side == 2:
			continue
		for x: float in [-1.0, 1.0]:
			var middle := (half + radius) * 0.5 + 0.1
			forge.box(Vector3(x * middle, y + h * 0.42, half + 0.2), Vector3((half - radius) * 0.62, h * 0.84, 0.4), "nbt")
	forge.xf = frame


static func _front(forge: Forge) -> void:
	forge.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, 29.4))
	Kit.wall(forge)
	forge.ambient(0.7, 1.0)
	Kit.panel(forge, Rect2(-6.4, 0.6, 12.8, 18.2), 0.0)
	forge.box(Vector3(0, 21.6, -0.65), Vector3(10.0, 5.6, 1.3), "bt")
	forge.box(Vector3(0, 25.0, -0.65), Vector3(11.2, 1.0, 2.6))
	Kit.frustum(forge, Vector3(0, 25.5, -0.65), Vector2(4.9, 0.65), Vector2(1.0, 0.65), 3.6, true)
	Kit.carved(forge)
	for y: float in [10.2, 18.1]:
		forge.box(Vector3(0, y, 0.4), Vector3(12.8, 1.2, 0.8), "new")
	for x: float in [-5.85, -3.75, 3.75, 5.85]:
		forge.box(Vector3(x, 9.0, 0.4), Vector3(0.7, 16.8, 0.7), "nbt")
	Kit.boss(forge, Vector3(0, 29.0, -0.65), Vector2(0.9, 1.6), 0.4, true)
	forge.paint(Kit.L.SMOOTH, DARK)
	Kit.panel(forge, Rect2(-1.9, 0.6, 3.8, 6.0), 0.05)
	Kit.disc(forge, Vector2(0, 14.15), 0.05, 1.7, 8)
	forge.paint(Kit.L.SMOOTH, Color(0.96, 0.93, 0.84), Kit.M.LAMP, 0, 14)
	Kit.disc(forge, Vector2(0, 26.95), 0.05, 1.0, 8)
	forge.xf = Transform3D.IDENTITY


## Bóveda de tres tablas, suficiente para que el lomo se lea curvo.
static func _roof(forge: Forge, frame: Transform3D, half: float, front: float, back: float) -> void:
	forge.xf = frame
	var arc := PackedVector2Array([Vector2(half, 16.5), Vector2(half * 0.5, 18.7), Vector2(-half * 0.5, 18.7), Vector2(-half, 16.5)])
	for i in 3:
		var a := arc[i]
		var b := arc[i + 1]
		forge.quad(Vector3(a.x, a.y, front), Vector3(a.x, a.y, back), Vector3(b.x, b.y, back), Vector3(b.x, b.y, front))
	for z: Vector2 in [Vector2(front, 1.0), Vector2(back, -1.0)]:
		var w := half * z.y
		forge.quad(Vector3(-w, 16.5, z.x), Vector3(w, 16.5, z.x), Vector3(w * 0.5, 18.7, z.x), Vector3(-w * 0.5, 18.7, z.x))
	forge.xf = Transform3D.IDENTITY


static func far(forge: Forge) -> void:
	Kit.wall(forge)
	forge.ambient(0.8, 1.0)
	for side: float in [-1.0, 1.0]:
		var x := side * TOWER.x
		forge.box(Vector3(x, 9.4, TOWER.z), Vector3(9.8, 18.8, 9.8), "bnt")
		Kit.turned(forge, Vector3(x, 18.8, TOWER.z), PackedVector2Array([Vector2(5.2, 0), Vector2(3.4, 23.8), Vector2(0.2, 32.0)]), 6)
	forge.box(Vector3(0, 8.4, -1.0), Vector3(14.0, 17.8, 58.0), "bn")
	forge.box(Vector3(0, 8.4, CROSSING), Vector3(32.0, 17.8, 12.0))
	Kit.frustum(forge, Vector3(0, 18.0, 29.0), Vector2(5.0, 0.6), Vector2(1.0, 0.6), 11.0)
	Kit.turned(forge, Vector3(0, 17.3, CROSSING), PackedVector2Array([Vector2(6.3, 0), Vector2(5.8, 7.5), Vector2(3.6, 12.0), Vector2(0.3, 16.0)]), 6)
