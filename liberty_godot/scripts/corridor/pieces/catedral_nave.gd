extends RefCounted
## Cuerpo de la Catedral detrás de las torres: naves laterales con contrafuertes, nave
## central con claristorio y bóveda, crucero, presbiterio, sacristías y cúpula octagonal.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Orders := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")

const FLOOR := 0.6
const TOP := 16.5
const NAVE := 6.4
const AISLE := 14.4
const ARM := 16.0
const CROSSING := -8.0
const DRUM := 5.6
const LIME := Color(1.0, 0.93, 0.86)


static func build(forge: Forge) -> void:
	for side: float in [-1.0, 1.0]:
		_aisle(forge, side)
		_arm(forge, side)
		_chancel_side(forge, side)
	_vaults(forge)
	_apse(forge)
	_dome(forge)
	forge.xf = Transform3D.IDENTITY


## Marco de un muro: su cara queda en z = 0 y mira hacia `yaw`.
static func _face(forge: Forge, yaw: float, origin: Vector3) -> void:
	forge.xf = Transform3D(Basis(Vector3.UP, yaw), origin)


## Lienzo con ventanas de medio punto hundidas 0.5 m, una por tramo.
static func _windows(forge: Forge, half: float, bays: int, foot: float, sill: float, spring: float, top: float, radius: float) -> void:
	var frame := forge.xf
	var bay := half * 2.0 / bays
	Kit.wall(forge)
	forge.ambient(0.6, 0.95)
	Kit.panel(forge, Rect2(-half, foot, half * 2.0, sill - foot), 0.0)
	for i in bays:
		forge.xf = frame * Transform3D(Basis.IDENTITY, Vector3(bay * (i + 0.5) - half, 0, 0))
		Kit.wall(forge)
		forge.ambient(0.95, 1.0)
		Kit.arch_wall(forge, -bay * 0.5, bay * 0.5, sill, top, radius, spring, 4)
		Kit.carved(forge)
		forge.ambient(0.5, 0.7)
		Kit.arch_sweep(forge, sill, spring, PackedVector2Array([Vector2(radius, -0.5), Vector2(radius + 0.1, 0.12)]), 4)
		forge.ambient(1.0, 1.0)
		Kit.arch_sweep(forge, sill, spring, PackedVector2Array([Vector2(radius + 0.1, 0.12), Vector2(radius + 0.42, 0.0)]), 4)
		forge.quad(Vector3(-radius, sill, 0), Vector3(radius, sill, 0), Vector3(radius, sill + 0.2, -0.5), Vector3(-radius, sill + 0.2, -0.5))
		forge.paint(Kit.L.SMOOTH, Color(0.62, 0.56, 0.44), Kit.M.GLASS, 40 + i * 9, 230)
		Kit.panel(forge, Rect2(-radius, sill, radius * 2.0, spring + radius - sill), -0.45)
	forge.xf = frame


static func _cornice(forge: Forge, half: float, y: float, out := 0.55) -> void:
	Kit.carved(forge)
	forge.ambient(0.75, 1.0)
	var steps := PackedVector2Array([Vector2(0.0, y - 0.9), Vector2(0.14, y - 0.75), Vector2(0.14, y - 0.4), Vector2(out, y - 0.15), Vector2(out, y + 0.1), Vector2(-0.3, y + 0.16)])
	for k in steps.size() - 1:
		var p := steps[k]
		var q := steps[k + 1]
		forge.quad(Vector3(-half, p.y, p.x), Vector3(half, p.y, p.x), Vector3(half, q.y, q.x), Vector3(-half, q.y, q.x))


## Nave lateral con contrafuertes escalonados y, encima y remetido, el claristorio.
static func _aisle(forge: Forge, side: float) -> void:
	_face(forge, side * PI * 0.5, Vector3(side * AISLE, 0, 9.2))
	_windows(forge, 11.2, 4, FLOOR, 4.8, 7.4, 11.5, 0.75)
	_cornice(forge, 11.2, 11.4)
	Kit.wall(forge)
	forge.ambient(0.5, 1.0)
	forge.quad(Vector3(-11.2, 11.5, 0), Vector3(11.2, 11.5, 0), Vector3(11.2, 12.3, NAVE - AISLE), Vector3(-11.2, 12.3, NAVE - AISLE))
	Kit.panel(forge, Rect2(-11.2, FLOOR, 22.4, 1.3), 0.25)
	for x: float in [-5.6, 0.0, 5.6]:
		forge.box(Vector3(x, 4.1, 0.7), Vector3(1.3, 7.0, 1.4), "nbt")
		Kit.frustum(forge, Vector3(x, 7.6, 0.35), Vector2(0.65, 1.05), Vector2(0.5, 0.4), 1.0)
		forge.box(Vector3(x, 9.5, 0.35), Vector3(1.0, 1.8, 0.8), "nb")
	_face(forge, side * PI * 0.5, Vector3(side * NAVE, 0, 9.2))
	_windows(forge, 11.2, 4, 12.2, 12.9, 14.0, TOP, 0.65)
	_cornice(forge, 11.2, TOP, 0.45)


## Brazo del crucero: fachada lateral con portada propia, pilastras y ventana alta.
static func _arm(forge: Forge, side: float) -> void:
	_face(forge, side * PI * 0.5, Vector3(side * ARM, 0, CROSSING))
	_windows(forge, 6.0, 1, 9.0, 10.6, 12.8, TOP, 1.0)
	_cornice(forge, 6.0, TOP)
	_side_door(forge)
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	for x: float in [-5.3, 5.3]:
		forge.box(Vector3(x, 8.1, 0.15), Vector3(1.4, 15.0, 0.3), "nbt")
	_face(forge, 0.0, Vector3(side * 11.2, 0, -2.0))
	Kit.wall(forge)
	Kit.panel(forge, Rect2(-4.8, FLOOR, 9.6, TOP - FLOOR), 0.0)
	_cornice(forge, 4.8, TOP)
	_face(forge, PI, Vector3(side * 11.2, 0, -14.0))
	Kit.wall(forge)
	Kit.panel(forge, Rect2(-4.8, FLOOR, 9.6, TOP - FLOOR), 0.0)
	_cornice(forge, 4.8, TOP)


static func _side_door(forge: Forge) -> void:
	Kit.wall(forge)
	forge.ambient(0.5, 1.0)
	Kit.arch_wall(forge, -6.0, 6.0, FLOOR, 9.0, 1.4, 4.0)
	Kit.carved(forge)
	Kit.arch_sweep(forge, FLOOR, 4.0, PackedVector2Array([Vector2(1.4, -0.8), Vector2(1.4, 0.2), Vector2(1.85, 0.2), Vector2(1.9, 0.0)]), 6)
	for x: float in [-2.5, 2.5]:
		Orders.column(forge, Vector3(x, FLOOR, 0.35), 0.3, 5.9, 7)
	forge.box(Vector3(0, 6.85, 0.35), Vector3(6.2, 0.7, 0.9), "n")
	Kit.boss(forge, Vector3(0, 7.9, 0.0), Vector2(0.9, 0.7), 0.4, true)
	forge.paint(Kit.L.SMOOTH, Color(0.30, 0.17, 0.09))
	forge.ambient(0.45, 0.7)
	Kit.panel(forge, Rect2(-1.4, FLOOR, 2.8, 4.8), -0.75)


static func _chancel_side(forge: Forge, side: float) -> void:
	_face(forge, side * PI * 0.5, Vector3(side * NAVE, 0, -22.0))
	_windows(forge, 8.0, 2, 9.0, 11.2, 13.4, TOP, 0.8)
	_cornice(forge, 8.0, TOP, 0.45)
	_face(forge, side * PI * 0.5, Vector3(side * 12.4, 0, -21.0))
	_windows(forge, 7.0, 2, FLOOR, 2.6, 4.6, 8.8, 0.7)
	_cornice(forge, 7.0, 8.9, 0.45)
	forge.xf = Transform3D.IDENTITY
	Kit.wall(forge)
	var x0 := minf(side * NAVE, side * 12.4)
	var x1 := maxf(side * NAVE, side * 12.4)
	forge.quad(Vector3(x0, 9.0, -14), Vector3(x1, 9.0, -14), Vector3(x1, 9.0, -28), Vector3(x0, 9.0, -28))
	forge.quad(Vector3(x1, FLOOR, -28), Vector3(x0, FLOOR, -28), Vector3(x0, 9.05, -28), Vector3(x1, 9.05, -28))
	# Tramo del presbiterio que asoma detrás de la sacristía.
	var a := Vector3(side * NAVE, FLOOR, -29.0 + side)
	var b := Vector3(side * NAVE, FLOOR, -29.0 - side)
	forge.quad(a, b, Vector3(b.x, 9.05, b.z), Vector3(a.x, 9.05, a.z))


## Bóvedas de cañón rebajado, encaladas: nave y presbiterio a lo largo, crucero a lo ancho.
static func _vaults(forge: Forge) -> void:
	forge.paint(Kit.L.STUCCO, LIME)
	forge.ambient(0.9, 1.0)
	_vault(forge, Transform3D.IDENTITY, NAVE + 0.1, 28.1, -30.1)
	_vault(forge, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, CROSSING)), 6.1, ARM + 0.1, -ARM - 0.1)


static func _vault(forge: Forge, frame: Transform3D, half: float, front: float, back: float) -> void:
	forge.xf = frame
	var rows: Array[PackedVector3Array] = []
	for i in 9:
		var angle := PI * i / 8.0
		var p := Vector2(cos(angle) * half, TOP + sin(angle) * 2.5)
		rows.append(PackedVector3Array([Vector3(p.x, p.y, front), Vector3(p.x, p.y, back)]))
	Kit.grid(forge, rows)
	# Tímpanos: cierran la bóveda. El delantero de la nave lo tapa la portada.
	for i in 8:
		var a := rows[i]
		var b := rows[i + 1]
		if front < 20.0:
			forge.tri(Vector3(0, TOP, front), a[0], b[0])
		forge.tri(Vector3(0, TOP, back), b[1], a[1])


static func _apse(forge: Forge) -> void:
	_face(forge, PI, Vector3(0, 0, -30.0))
	Kit.wall(forge)
	forge.ambient(0.5, 1.0)
	Kit.panel(forge, Rect2(-NAVE, FLOOR, NAVE * 2.0, TOP - FLOOR), 0.0)
	_cornice(forge, NAVE, TOP, 0.45)
	Kit.ring_sweep(forge, Vector2(0, 11.5), 8, PackedVector2Array([Vector2(1.1, 0.04), Vector2(1.4, 0.3), Vector2(1.7, 0.0)]))
	for x: float in [-5.5, 5.5]:
		forge.box(Vector3(x, 6.6, 0.45), Vector3(1.8, 12.0, 0.9), "nbt")
		Kit.frustum(forge, Vector3(x, 12.6, 0.45), Vector2(0.9, 0.45), Vector2(0.9, 0.02), 1.2)
	forge.paint(Kit.L.SMOOTH, Color(0.62, 0.56, 0.44), Kit.M.GLASS, 90, 230)
	Kit.disc(forge, Vector2(0, 11.5), 0.05, 1.15, 8)


## Cúpula: dado, tambor octagonal con ocho ventanas, media naranja con costillas y linterna.
static func _dome(forge: Forge) -> void:
	forge.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, CROSSING))
	Kit.wall(forge)
	forge.ambient(0.7, 1.0)
	forge.box(Vector3(0, 17.7, 0), Vector3(13.4, 3.2, 13.4))
	for i in 8:
		_face(forge, TAU * i / 8.0, Vector3(sin(TAU * i / 8.0) * DRUM, 0, CROSSING + cos(TAU * i / 8.0) * DRUM))
		_windows(forge, DRUM * tan(PI / 8.0), 1, 19.2, 19.9, 21.8, 23.6, 0.62)
	forge.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, CROSSING))
	Kit.carved(forge)
	forge.ambient(0.75, 1.0)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(6.05, 23.3), Vector2(6.2, 23.6), Vector2(6.75, 24.0), Vector2(6.75, 24.35), Vector2(6.0, 24.45)]), 8, TAU, PI / 8.0)
	var shell := PackedVector2Array([Vector2(6.1, 24.4), Vector2(5.85, 26.1), Vector2(4.95, 27.9), Vector2(3.3, 29.5), Vector2(1.3, 30.3)])
	for i in 8:
		var angle := TAU * (i + 0.5) / 8.0
		var way := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-way.z, 0, way.x) * -0.2
		var rows: Array[PackedVector3Array] = []
		for p in shell:
			rows.append(PackedVector3Array([way * (p.x + 0.16) + Vector3(0, p.y + 0.08, 0) - side, way * (p.x + 0.16) + Vector3(0, p.y + 0.08, 0) + side]))
		Kit.grid(forge, rows)
	forge.paint(Kit.L.STUCCO, LIME)
	forge.lathe(Vector3.ZERO, shell, 8, TAU, PI / 8.0)
	_lantern(forge, 30.2)


static func _lantern(forge: Forge, y: float) -> void:
	Kit.carved(forge)
	forge.lathe(Vector3(0, y, 0), PackedVector2Array([Vector2(1.6, 0.0), Vector2(1.6, 0.4), Vector2(1.05, 0.5), Vector2(1.05, 2.4), Vector2(1.5, 2.65), Vector2(1.5, 2.9), Vector2(1.0, 3.6), Vector2(0.1, 4.0)]), 8, TAU, PI / 8.0)
	forge.paint(Kit.L.SMOOTH, Color(0.95, 0.66, 0.42), Kit.M.LAMP, 0, 10)
	var frame := forge.xf
	for i in 4:
		forge.xf = frame * Transform3D(Basis(Vector3.UP, TAU * i / 4.0), Vector3.ZERO)
		Kit.panel(forge, Rect2(-0.26, y + 0.8, 0.52, 1.3), 1.0)
	forge.xf = frame
	Orders.cross(forge, Vector3(0, y + 3.9, 0), 2.4)
