extends RefCounted
## Portada barroca de la Catedral: retablo de cantera de tres cuerpos entre las torres,
## con puerta abocinada, ventana coral octagonal, santos en nichos y remate mixtilíneo.
## Se dibuja con el muro en z = 0. `catedral.gd` la coloca en su sitio.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Orders := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Crest := preload("res://scripts/corridor/pieces/catedral_remate.gd")

const FLOOR := 0.6
const HALF := 6.4
const DOOR_SPRING := 5.2
const CORAL := Vector2(0, 14.15)
const BAY := 4.8


static func build(forge: Forge) -> void:
	_door(forge)
	_first_body(forge)
	_coral_window(forge)
	_second_body(forge)
	_returns(forge)
	Crest.build(forge)


## Canto de las torres que asoma por delante del paño: cierra la rendija entre ambos.
static func _returns(forge: Forge) -> void:
	Kit.wall(forge)
	forge.ambient(0.6, 0.9)
	for side: float in [-1.0, 1.0]:
		var x := side * HALF
		var near := 0.6 if side < 0.0 else 0.0
		forge.quad(Vector3(x, FLOOR, near), Vector3(x, FLOOR, 0.6 - near), Vector3(x, 17.4, 0.6 - near), Vector3(x, 17.4, near))


## Puerta: tres arquivoltas escalonadas que hunden el vano 1.6 m, y hojas de madera entablerada.
static func _door(forge: Forge) -> void:
	Kit.wall(forge)
	forge.ambient(0.55, 1.0)
	Kit.arch_wall(forge, -3.3, 3.3, FLOOR, 9.6, 2.7, DOOR_SPRING, 8)
	Kit.carved(forge)
	forge.ambient(0.5, 0.8)
	Kit.arch_sweep(forge, FLOOR, DOOR_SPRING, PackedVector2Array([Vector2(1.9, -1.6), Vector2(1.9, -1.0), Vector2(2.3, -1.0), Vector2(2.3, -0.5), Vector2(2.7, -0.5), Vector2(2.7, 0.14)]), 8)
	forge.ambient(0.7, 1.0)
	Kit.arch_sweep(forge, FLOOR, DOOR_SPRING, PackedVector2Array([Vector2(2.7, 0.14), Vector2(3.05, 0.2), Vector2(3.1, 0.0)]), 8)
	# Dovelas talladas en la arquivolta exterior y clave con escudo.
	for i in 9:
		var angle := PI * (i + 0.5) / 9.0
		Kit.boss(forge, Vector3(cos(angle) * 2.88, DOOR_SPRING + sin(angle) * 2.88, 0.17), Vector2(0.2, 0.2), 0.16, true)
	forge.box(Vector3(0, 8.25, 0.25), Vector3(0.9, 1.1, 0.5), "n")
	Kit.boss(forge, Vector3(0, 8.25, 0.5), Vector2(0.38, 0.46), 0.22, true)
	for side: float in [-1.0, 1.0]:
		for spot: Vector2 in [Vector2(2.75, 8.6), Vector2(2.95, 7.7), Vector2(2.0, 8.95), Vector2(1.2, 9.05)]:
			Kit.boss(forge, Vector3(side * spot.x, spot.y, 0.0), Vector2(0.3, 0.24), 0.16, true)
	forge.paint(Kit.L.SMOOTH, Color(0.30, 0.17, 0.09))
	forge.ambient(0.45, 0.6)
	Kit.panel(forge, Rect2(-1.9, FLOOR, 3.8, DOOR_SPRING - FLOOR), -1.5)
	var path := Kit.arch_path(1.9, FLOOR, DOOR_SPRING, -1.5, 8)
	for i in range(1, 9):
		forge.tri(Vector3(0, DOOR_SPRING, -1.5), path[i + 1], path[i])
	forge.paint(Kit.L.SMOOTH, Color(0.36, 0.21, 0.11))
	for column in 4:
		for row in 4:
			Kit.boss(forge, Vector3(-1.38 + column * 0.92, 1.25 + row * 1.1, -1.5), Vector2(0.38, 0.45), 0.12)
	forge.box(Vector3(0, DOOR_SPRING, -1.42), Vector3(3.8, 0.22, 0.2), "newb")


## Primer cuerpo: columnas estriadas pareadas sobre pedestal, apóstoles en los intercolumnios.
static func _first_body(forge: Forge) -> void:
	for side: float in [-1.0, 1.0]:
		_niche_bay(forge, side * BAY, Rect2(-1.5 if side > 0.0 else -1.6, FLOOR, 3.1, 9.0), 3.5, 0.5, 3.3)
		_pedestal(forge, side * BAY, FLOOR, 1.7)
		for step: float in [-1.05, 1.05]:
			forge.ambient(0.65, 1.0)
			Orders.rich_column(forge, Vector3(side * BAY + step, FLOOR + 1.7, 0.55), 0.34, 9.6 - FLOOR - 1.7)
	_entablature(forge, 9.6, 1.2, HALF)
	for i in 9:
		Kit.boss(forge, Vector3(-2.8 + i * 0.7, 10.15, 0.33), Vector2(0.28, 0.2), 0.12, i % 2 == 0)


## Ventana coral: octágono abocinado con tracería y vidrio, que de noche deja ver luz.
static func _coral_window(forge: Forge) -> void:
	const R := 1.8
	var flat := R * cos(PI / 8.0)
	Kit.wall(forge)
	forge.ambient(0.8, 1.0)
	Kit.rect_wall(forge, Rect2(-3.3, 10.8, 6.6, 6.6), Rect2(CORAL.x - flat, CORAL.y - flat, flat * 2.0, flat * 2.0))
	var near := R * sin(PI / 8.0)
	for i in 4:
		var turn := Transform2D(PI * 0.5 * i, CORAL)
		var p: Vector2 = turn * Vector2(flat, flat)
		var a: Vector2 = turn * Vector2(near, flat)
		var b: Vector2 = turn * Vector2(flat, near)
		forge.tri(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(p.x, p.y, 0))
	Kit.carved(forge)
	forge.ambient(0.6, 0.6)
	Kit.ring_sweep(forge, CORAL, 8, PackedVector2Array([Vector2(1.35, -0.9), Vector2(R, 0.0)]))
	forge.ambient(1.0, 1.0)
	Kit.ring_sweep(forge, CORAL, 8, PackedVector2Array([Vector2(R, 0.0), Vector2(R, 0.22), Vector2(2.1, 0.3), Vector2(2.35, 0.14), Vector2(2.35, 0.0)]))
	var frame := forge.xf
	for i in 8:
		var way := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
		Kit.boss(forge, Vector3(CORAL.x + way.x * 2.1, CORAL.y + way.y * 2.1, 0.28), Vector2(0.24, 0.24), 0.16, true)
		forge.xf = frame * Transform3D(Basis(Vector3.BACK, way.angle()), Vector3(CORAL.x, CORAL.y, 0))
		Kit.panel(forge, Rect2(0.5, -0.05, 0.9, 0.1), -0.74)
		forge.xf = frame
	Kit.ring_sweep(forge, CORAL, 8, PackedVector2Array([Vector2(0.42, -0.74), Vector2(0.56, -0.74)]))
	forge.paint(Kit.L.SMOOTH, Color(0.75, 0.62, 0.42), Kit.M.GLASS, 77, 255)
	Kit.disc(forge, CORAL, -0.86, 1.4, 8)


## Segundo cuerpo: columnas salomónicas y cuatro santos más, con follaje junto a la ventana.
static func _second_body(forge: Forge) -> void:
	for side: float in [-1.0, 1.0]:
		_niche_bay(forge, side * BAY, Rect2(-1.5 if side > 0.0 else -1.6, 10.8, 3.1, 6.6), 12.9, 0.48, 2.7)
		_pedestal(forge, side * BAY, 10.8, 1.2)
		for step: float in [-1.05, 1.05]:
			forge.ambient(0.75, 1.0)
			Orders.twisted_column(forge, Vector3(side * BAY + step, 12.0, 0.5), 0.33, 5.4)
		for i in 7:
			Kit.boss(forge, Vector3(side * 2.75, 11.5 + i * 0.87, 0.0), Vector2(0.24, 0.4) if i % 2 == 0 else Vector2(0.34, 0.24), 0.16, true)
	_entablature(forge, 17.4, 1.4, HALF)
	for i in 9:
		Kit.boss(forge, Vector3(-2.8 + i * 0.7, 18.05, 0.33), Vector2(0.28, 0.22), 0.12, i % 2 == 0)


## Entrecalle: paño con el nicho ya excavado, medallón encima y roleo debajo.
static func _niche_bay(forge: Forge, x: float, area: Rect2, foot: float, radius: float, height: float) -> void:
	var frame := forge.xf
	forge.xf = frame * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0))
	Kit.wall(forge)
	forge.ambient(0.6, 1.0)
	Kit.panel(forge, Rect2(area.position, Vector2(area.size.x, foot - area.position.y)), 0.0)
	Kit.arch_wall(forge, area.position.x, area.end.x, foot, area.end.y, radius, foot + height - radius)
	Kit.carved(forge)
	Orders.niche(forge, Vector3(0, foot, 0), radius, height)
	var middle := (foot + height + area.end.y) * 0.5 + 0.1
	Kit.boss(forge, Vector3(0, middle, 0), Vector2(0.52, 0.52), 0.24, true)
	for step: float in [-0.42, 0.42]:
		Kit.boss(forge, Vector3(step, middle + 0.5, 0), Vector2(0.24, 0.24), 0.14, true)
	forge.xf = frame


## Pedestal corrido bajo cada par de columnas, con tableros de punta de diamante.
static func _pedestal(forge: Forge, x: float, y: float, h: float) -> void:
	Kit.carved(forge)
	forge.ambient(0.55, 0.95)
	for step: float in [-1.05, 1.05]:
		var spot := Vector2(x + step, 0.5)
		Kit.moulding(forge, spot, Vector2(0.44, 0.44), PackedVector2Array([Vector2(0.12, y), Vector2(0.12, y + h * 0.16), Vector2(0.0, y + h * 0.2),
			Vector2(0.0, y + h * 0.86), Vector2(0.12, y + h), Vector2(-0.44, y + h)]), "n")
		Kit.boss(forge, Vector3(spot.x, y + h * 0.53, 0.94), Vector2(0.28, h * 0.22), 0.12)
	forge.box(Vector3(x, y + h * 0.5, 0.2), Vector3(1.4, h * 0.9, 0.4), "nbew")


## Entablamento quebrado: corrido en el paño y con ressalto sobre cada par de columnas.
static func _entablature(forge: Forge, y: float, h: float, half: float) -> void:
	Kit.carved(forge)
	forge.ambient(0.7, 1.0)
	Kit.moulding(forge, Vector2(0, -0.5), Vector2(half, 0.5), Kit.entablature(y, h, 0.4, 0.85), "new")
	for side: float in [-1.0, 1.0]:
		Kit.moulding(forge, Vector2(side * BAY, 0.3), Vector2(1.5, 0.35), Kit.entablature(y, h, 0.3, 0.75), "n")
