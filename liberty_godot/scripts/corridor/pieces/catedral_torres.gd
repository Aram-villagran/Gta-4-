extends RefCounted
## Torre de la Catedral de Chihuahua: cubo liso con pilastras, tres cuerpos de
## campanario que disminuyen, columnas pareadas en las cuatro caras, cupulín y cruz.
## Origen en el eje de la torre, a nivel de piso. `outer` = +1 torre derecha, -1 izquierda.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Orders := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")

const HALF := 4.8
const FLOOR := 0.6
const BASE_TOP := 17.4
## Por cuerpo: arranque, altura, medio ancho del muro y radio del vano.
const TIERS: Array[Array] = [[18.8, 9.6, 3.95, 1.2], [28.4, 8.0, 3.3, 1.02], [36.4, 6.2, 2.65, 0.82]]
const CROWN := 42.6


static func build(forge: Forge, center: Vector3, outer: float) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis.IDENTITY, center)
	_base(forge, outer)
	for tier: Array in TIERS:
		_tier(forge, tier[0], tier[1], tier[2], tier[3])
	_cupola(forge)
	forge.xf = home


## Cubo: zócalo, muro con dos ventanas por cara vista, pilastras de esquina y cornisas.
static func _base(forge: Forge, outer: float) -> void:
	var frame := forge.xf
	for side in 4:
		# La cara que mira a la nave queda tapada hasta la azotea.
		if (side == 1 and outer < 0.0) or (side == 3 and outer > 0.0):
			continue
		forge.xf = frame * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, HALF))
		_base_face(forge, side != 2)
	forge.xf = frame
	var hidden := "w" if outer > 0.0 else "e"
	var half := Vector2(HALF, HALF)
	Kit.carved(forge)
	forge.ambient(0.4, 0.9)
	Kit.moulding(forge, Vector2.ZERO, half, PackedVector2Array([Vector2(0.42, FLOOR), Vector2(0.42, 1.7), Vector2(0.3, 1.95), Vector2(0.0, 2.05)]), hidden)
	forge.ambient(0.75, 1.0)
	Kit.moulding(forge, Vector2.ZERO, half, PackedVector2Array([Vector2(0.0, 9.7), Vector2(0.24, 9.8), Vector2(0.24, 10.2), Vector2(0.55, 10.55), Vector2(0.55, 10.8), Vector2(0.0, 10.95)]), hidden)
	Kit.moulding(forge, Vector2.ZERO, half, Kit.high_entablature(BASE_TOP, 1.4, 0.3, 0.8))
	forge.quad(Vector3(-HALF, 18.86, HALF), Vector3(HALF, 18.86, HALF), Vector3(HALF, 18.86, -HALF), Vector3(-HALF, 18.86, -HALF))


static func _base_face(forge: Forge, windows: bool) -> void:
	var low := Rect2(-HALF, FLOOR, HALF * 2.0, 9.4)
	var high := Rect2(-HALF, 10.0, HALF * 2.0, BASE_TOP - 10.0)
	Kit.wall(forge)
	forge.ambient(0.6, 1.0)
	if windows:
		Kit.arch_wall(forge, -HALF, HALF, 0.0, 10.0, 0.75, 7.0)
		Kit.rect_wall(forge, high, Rect2(-0.8, 12.4, 1.6, 2.6))
		_window(forge)
	else:
		Kit.panel(forge, low, 0.0)
		Kit.panel(forge, high, 0.0)
	Kit.carved(forge)
	forge.ambient(0.65, 1.0)
	for x: float in [-3.95, 3.95]:
		forge.box(Vector3(x, 5.8, 0.12), Vector3(1.4, 8.0, 0.24), "bnt")
		forge.box(Vector3(x, 14.1, 0.12), Vector3(1.4, 6.6, 0.24), "bnt")


## Ventana baja de medio punto (tapiada abajo por el antepecho) y ventana alta recta.
static func _window(forge: Forge) -> void:
	Kit.panel(forge, Rect2(-0.75, 0.0, 1.5, 4.6), 0.0)
	forge.ambient(0.45, 0.6)
	Kit.arch_sweep(forge, 4.6, 7.0, PackedVector2Array([Vector2(0.75, -0.6), Vector2(0.75, 0.05)]), 6)
	forge.quad(Vector3(-0.8, 12.4, 0), Vector3(-0.8, 12.4, -0.6), Vector3(-0.8, 15.0, -0.6), Vector3(-0.8, 15.0, 0))
	forge.quad(Vector3(0.8, 12.4, -0.6), Vector3(0.8, 12.4, 0), Vector3(0.8, 15.0, 0), Vector3(0.8, 15.0, -0.6))
	forge.quad(Vector3(-0.8, 15.0, 0), Vector3(0.8, 15.0, 0), Vector3(0.8, 15.0, -0.6), Vector3(-0.8, 15.0, -0.6))
	Kit.carved(forge)
	forge.ambient(0.8, 1.0)
	Kit.arch_sweep(forge, 4.6, 7.0, PackedVector2Array([Vector2(0.75, 0.05), Vector2(0.75, 0.16), Vector2(1.05, 0.16), Vector2(1.12, 0.0)]), 6)
	for x: float in [-1.0, 1.0]:
		forge.box(Vector3(x, 13.7, 0.08), Vector3(0.36, 2.6, 0.16), "bnt")
	forge.box(Vector3(0, 4.5, 0.15), Vector3(2.6, 0.3, 0.5), "n")
	forge.box(Vector3(0, 12.25, 0.15), Vector3(2.6, 0.3, 0.5), "n")
	forge.box(Vector3(0, 15.2, 0.12), Vector3(2.9, 0.4, 0.44), "n")
	forge.paint(Kit.L.SMOOTH, Color(0.5, 0.6, 0.7), Kit.M.GLASS, 31, 255)
	Kit.panel(forge, Rect2(-0.8, 4.6, 1.6, 3.2), -0.55)
	Kit.panel(forge, Rect2(-0.8, 12.4, 1.6, 2.6), -0.55)
	Kit.iron(forge)
	for x: float in [-0.4, 0.0, 0.4]:
		Kit.panel(forge, Rect2(x - 0.03, 4.6, 0.06, 3.1), -0.3)
		Kit.panel(forge, Rect2(x - 0.03, 12.4, 0.06, 2.6), -0.3)


## Un cuerpo de campanario: cuatro caras iguales, piso, plafón, entablamento y campana.
static func _tier(forge: Forge, y: float, h: float, half: float, radius: float) -> void:
	var frame := forge.xf
	for side in 4:
		forge.xf = frame * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, y, half))
		_tier_face(forge, h, half, radius, side == 2)
	forge.xf = frame * Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
	var in_half := half - 0.7
	var spring := h * 0.52
	# El plafón es luminaria de noche: el campanario se ve encendido desde la calle.
	forge.paint(Kit.L.SMOOTH, Color(0.95, 0.66, 0.42), Kit.M.LAMP, 0, 9)
	forge.ambient(0.35, 0.35)
	var lid := h * 0.8
	forge.quad(Vector3(-in_half, lid, -in_half), Vector3(in_half, lid, -in_half), Vector3(in_half, lid, in_half), Vector3(-in_half, lid, in_half))
	Kit.carved(forge)
	forge.ambient(0.7, 1.0)
	Kit.moulding(forge, Vector2.ZERO, Vector2(half, half), Kit.high_entablature(h * 0.82, h * 0.13, 0.74, 1.12))
	var edge := half + 0.55
	Kit.moulding(forge, Vector2.ZERO, Vector2(edge, edge), PackedVector2Array([Vector2(0.0, h * 0.95), Vector2(0.0, h)]))
	forge.quad(Vector3(-edge, h, edge), Vector3(edge, h, edge), Vector3(edge, h, -edge), Vector3(-edge, h, -edge))
	for i in 4:
		var corner := Vector3(edge - 0.1 if i % 3 == 0 else 0.1 - edge, h, edge - 0.1 if i < 2 else 0.1 - edge)
		Orders.pinnacle(forge, corner, 0.3, h * 0.24)
	Orders.bell(forge, Vector3(0, spring + radius * 0.75, 0), radius * 0.72)
	forge.xf = frame


## Cara de un cuerpo: basamento, vano con arquivolta y clave, dos pares de columnas.
static func _tier_face(forge: Forge, h: float, half: float, radius: float, rear: bool) -> void:
	var top := h * 0.82
	var foot := h * 0.115
	var spring := h * 0.52
	Kit.wall(forge)
	forge.ambient(0.72, 0.95)
	Kit.arch_wall(forge, -half, half, 0.0, top, radius, spring)
	forge.ambient(0.35, 0.5)
	Kit.arch_sweep(forge, foot, spring, PackedVector2Array([Vector2(radius, -0.7), Vector2(radius, 0.0)]), 6)
	_inner_wall(forge, half - 0.7, top, radius, spring)
	Kit.carved(forge)
	forge.ambient(0.75, 1.0)
	if not rear:
		Kit.arch_sweep(forge, foot, spring, PackedVector2Array([Vector2(radius, 0.12), Vector2(radius + 0.24, 0.12), Vector2(radius + 0.3, 0.0)]), 6)
		Kit.boss(forge, Vector3(0, spring + radius + 0.2, 0.08), Vector2(0.22, 0.36), 0.24)
	forge.box(Vector3(0, foot * 0.5, -0.1), Vector3(radius * 2.0, foot, 0.5), "bew")
	var reach := (half - radius) * 0.5
	var middle := radius + reach + 0.12
	var r := half * 0.082
	for sign: float in [-1.0, 1.0]:
		forge.ambient(0.7, 1.0)
		if rear:
			forge.box(Vector3(sign * middle, top * 0.5, 0.3), Vector3(reach * 1.4, top, 0.6), "nbt")
			continue
		forge.box(Vector3(sign * middle, foot * 0.5, 0.36), Vector3(reach * 1.86, foot, 0.8), "nb")
		for step: float in [-1.0, 1.0]:
			var x := sign * middle + step * reach * 0.52
			Orders.column(forge, Vector3(x, foot, 0.38), r, top - foot, 6 if half > 3.5 else 5)


## Trasdós del muro visto a través de los vanos: sin él la torre se vería hueca.
static func _inner_wall(forge: Forge, half: float, top: float, radius: float, spring: float) -> void:
	forge.paint(Kit.L.SMOOTH, Color(0.95, 0.66, 0.42), Kit.M.LAMP, 0, 7)
	Kit.arch_wall(forge, half, -half, 0.0, top, radius, spring, 6, -0.7)


## Cupulín: tambor octagonal, media naranja con costillas, linternilla y cruz.
static func _cupola(forge: Forge) -> void:
	var base := Vector3(0, CROWN, 0)
	Kit.carved(forge)
	forge.ambient(0.7, 1.0)
	forge.lathe(base, PackedVector2Array([Vector2(2.6, 0.0), Vector2(2.6, 0.9), Vector2(2.9, 1.05), Vector2(2.9, 1.3), Vector2(2.4, 1.35)]), 8, TAU, PI / 8.0)
	Kit.wall(forge)
	var shell := PackedVector2Array([Vector2(2.4, 1.3), Vector2(2.35, 2.1), Vector2(2.0, 3.1), Vector2(1.35, 3.9), Vector2(0.7, 4.25)])
	Kit.turned(forge, base, shell, 16)
	Kit.carved(forge)
	for i in 8:
		var way := Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0))
		var side := Vector3(-way.z, 0, way.x) * -0.13
		var rows: Array[PackedVector3Array] = []
		for p in shell:
			var spine := base + way * (p.x + 0.09) + Vector3(0, p.y + 0.05, 0)
			rows.append(PackedVector3Array([spine - side, spine + side]))
		Kit.grid(forge, rows)
	var top := CROWN + 4.15
	forge.lathe(Vector3(0, top, 0), PackedVector2Array([Vector2(1.0, 0.0), Vector2(1.0, 0.3), Vector2(0.66, 0.36), Vector2(0.66, 1.8), Vector2(1.0, 1.95), Vector2(1.0, 2.15), Vector2(0.6, 2.75), Vector2(0.12, 3.2)]), 8, TAU, PI / 8.0)
	forge.paint(Kit.L.SMOOTH, Color(0.95, 0.66, 0.42), Kit.M.LAMP, 0, 10)
	for i in 4:
		var way := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0))
		forge.box(Vector3(0, top + 1.05, 0) + way * 0.44, Vector3(0.38, 1.0, 0.38), "bt")
	Orders.cross(forge, Vector3(0, top + 3.1, 0), 2.2)
