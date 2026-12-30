extends RefCounted
## Tercer cuerpo y remate de la portada: estípites, santo patrono, roleos laterales,
## frontón mixtilíneo con reloj y ángel. Se levanta exento sobre la azotea.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Orders := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")

const FOOT := 18.8
const TOP := 24.2
const HALF := 5.0
const THICK := 1.3
const CLOCK := Vector2(0, 26.95)
## Medio ancho y altura del contorno del frontón, de abajo a arriba.
const GABLE: Array[Vector2] = [Vector2(5.0, 25.4), Vector2(4.9, 25.9), Vector2(4.2, 26.15), Vector2(3.6, 26.7), Vector2(3.35, 27.4),
	Vector2(2.7, 27.6), Vector2(2.1, 28.1), Vector2(1.6, 28.8), Vector2(0.8, 29.1)]


static func build(forge: Forge) -> void:
	_body(forge)
	_volutes(forge)
	_gable(forge)
	_clock(forge)
	_angel(forge, Vector3(0, 29.1, -THICK * 0.5))


static func _body(forge: Forge) -> void:
	var frame := forge.xf
	Kit.wall(forge)
	forge.ambient(0.75, 1.0)
	Kit.panel(forge, Rect2(-1.35, FOOT, 2.7, 0.9), 0.0)
	Kit.arch_wall(forge, -1.35, 1.35, FOOT + 0.9, TOP, 0.8, 22.4)
	for side: float in [-1.0, 1.0]:
		forge.xf = frame * Transform3D(Basis.IDENTITY, Vector3(side * 2.9, 0, 0))
		var left := -1.55 if side > 0.0 else -2.1
		Kit.panel(forge, Rect2(left, FOOT, 3.65, 1.3), 0.0)
		Kit.arch_wall(forge, left, left + 3.65, FOOT + 1.3, TOP, 0.42, 22.2)
	forge.xf = frame
	# La espalda y los costados se ven desde la azotea y desde la calle lateral.
	forge.quad(Vector3(HALF, FOOT, -THICK), Vector3(-HALF, FOOT, -THICK), Vector3(-HALF, 25.4, -THICK), Vector3(HALF, 25.4, -THICK))
	forge.quad(Vector3(HALF, FOOT, 0), Vector3(HALF, FOOT, -THICK), Vector3(HALF, TOP, -THICK), Vector3(HALF, TOP, 0))
	forge.quad(Vector3(-HALF, FOOT, -THICK), Vector3(-HALF, FOOT, 0), Vector3(-HALF, TOP, 0), Vector3(-HALF, TOP, -THICK))
	Kit.carved(forge)
	Orders.niche(forge, Vector3(0, FOOT + 0.9, 0), 0.8, 3.5)
	for side: float in [-1.0, 1.0]:
		Orders.niche(forge, Vector3(side * 2.9, FOOT + 1.3, 0), 0.42, 2.52)
		for x: float in [1.9, 3.9]:
			forge.box(Vector3(side * x, FOOT + 0.4, 0.4), Vector3(1.0, 0.8, 0.8), "nb")
			Orders.estipite(forge, Vector3(side * x, FOOT + 0.8, 0.42), 0.32, TOP - FOOT - 0.8)
		for y: float in [23.0, 23.6]:
			Kit.boss(forge, Vector3(side * 2.9, y, 0), Vector2(0.34, 0.26), 0.16, true)
		Kit.boss(forge, Vector3(side * 0.95, 23.7, 0), Vector2(0.3, 0.3), 0.16, true)
	Kit.moulding(forge, Vector2(0, -THICK * 0.5), Vector2(HALF, THICK * 0.5), Kit.entablature(TOP, 1.2, 0.35, 0.8))


## Roleos que bajan del tercer cuerpo a la cornisa: perfil en S recortado contra el cielo.
static func _volutes(forge: Forge) -> void:
	const CURVE: Array[Vector2] = [Vector2(5.0, 23.4), Vector2(5.15, 22.6), Vector2(5.35, 21.6), Vector2(5.8, 20.8), Vector2(6.5, 20.4), Vector2(7.1, 20.1), Vector2(7.25, 19.5), Vector2(7.1, 18.8)]
	Kit.carved(forge)
	forge.ambient(0.75, 1.0)
	for side: float in [-1.0, 1.0]:
		for i in CURVE.size() - 1:
			var a := CURVE[i] if side > 0.0 else CURVE[i + 1]
			var b := CURVE[i + 1] if side > 0.0 else CURVE[i]
			var x0 := side * a.x
			var x1 := side * b.x
			forge.quad(Vector3(x0, 18.8, 0.0), Vector3(x1, 18.8, 0.0), Vector3(x1, b.y, 0.0), Vector3(x0, a.y, 0.0))
			forge.quad(Vector3(x1, 18.8, -0.6), Vector3(x0, 18.8, -0.6), Vector3(x0, a.y, -0.6), Vector3(x1, b.y, -0.6))
			forge.quad(Vector3(x0, a.y, 0.0), Vector3(x1, b.y, 0.0), Vector3(x1, b.y, -0.6), Vector3(x0, a.y, -0.6))
		Kit.ring_sweep(forge, Vector2(side * 6.35, 19.65), 8, PackedVector2Array([Vector2(0.34, 0.05), Vector2(0.5, 0.24), Vector2(0.66, 0.0)]))
		Kit.boss(forge, Vector3(side * 6.35, 19.65, 0.02), Vector2(0.24, 0.24), 0.2, true)


## Frontón mixtilíneo: frente, espalda, canto y un bocel que recorre el contorno.
static func _gable(forge: Forge) -> void:
	for i in GABLE.size() - 1:
		var a := GABLE[i]
		var b := GABLE[i + 1]
		Kit.wall(forge)
		forge.ambient(0.95, 1.0)
		forge.quad(Vector3(-a.x, a.y, 0), Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(-b.x, b.y, 0))
		forge.quad(Vector3(a.x, a.y, -THICK), Vector3(-a.x, a.y, -THICK), Vector3(-b.x, b.y, -THICK), Vector3(b.x, b.y, -THICK))
		Kit.carved(forge)
		var reach := THICK + 0.5
		for side: float in [-1.0, 1.0]:
			var p := Vector3(side * a.x, a.y, -THICK * 0.5)
			var q := Vector3(side * b.x, b.y, -THICK * 0.5)
			if side < 0.0:
				var swap := p
				p = q
				q = swap
			var lift := Vector3(side * (b.y - a.y), a.x - b.x, 0).normalized() * 0.16
			var deep := Vector3(0, 0, reach * 0.5)
			forge.quad(q + lift + deep, p + lift + deep, p + lift - deep, q + lift - deep)
			forge.quad(q - lift + deep, p - lift + deep, p + lift + deep, q + lift + deep)
			forge.quad(p - lift - deep, q - lift - deep, q + lift - deep, p + lift - deep)
	for side: float in [-1.0, 1.0]:
		Orders.pinnacle(forge, Vector3(side * 4.55, 25.9, -THICK * 0.5), 0.34, 2.2)
		Orders.pinnacle(forge, Vector3(side * 3.0, 27.5, -THICK * 0.5), 0.28, 1.7)
		for spot: Vector2 in [Vector2(1.7, 26.2), Vector2(2.5, 26.4), Vector2(3.4, 25.85), Vector2(1.55, 27.6)]:
			Kit.boss(forge, Vector3(side * spot.x, spot.y, 0), Vector2(0.36, 0.28), 0.18, true)


static func _clock(forge: Forge) -> void:
	Kit.carved(forge)
	forge.ambient(1.0, 1.0)
	Kit.ring_sweep(forge, CLOCK, 14, PackedVector2Array([Vector2(0.94, 0.08), Vector2(1.06, 0.26), Vector2(1.26, 0.0)]))
	forge.paint(Kit.L.SMOOTH, Color(0.96, 0.93, 0.84), Kit.M.LAMP, 0, 14)
	Kit.disc(forge, CLOCK, 0.1, 0.95, 14)
	Kit.iron(forge)
	var frame := forge.xf
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0)
		forge.xf = frame * Transform3D(Basis(Vector3.BACK, way.angle()), Vector3(CLOCK.x, CLOCK.y, 0))
		Kit.panel(forge, Rect2(0.68, -0.03, 0.18, 0.06), 0.12)
	forge.xf = frame
	var hub := Vector3(CLOCK.x, CLOCK.y, 0.14)
	forge.beam(hub, hub + Vector3(-0.38, 0.32, 0), 0.08, 0.03, Vector3.BACK)
	forge.beam(hub, hub + Vector3(0.36, 0.58, 0), 0.06, 0.03, Vector3.BACK)


## Ángel del remate, con alas abiertas y pedestal.
static func _angel(forge: Forge, foot: Vector3) -> void:
	Kit.carved(forge)
	Kit.moulding(forge, Vector2(foot.x, foot.z), Vector2(0.55, 0.55), PackedVector2Array([Vector2(0.1, foot.y - 0.1), Vector2(0.0, foot.y + 0.15), Vector2(0.0, foot.y + 0.55), Vector2(0.15, foot.y + 0.7), Vector2(-0.55, foot.y + 0.75)]))
	var stand := foot + Vector3(0, 0.72, 0)
	Orders.figure(forge, stand, 2.1)
	for side: float in [-1.0, 1.0]:
		var root := stand + Vector3(side * 0.12, 1.55, -0.22)
		forge.beam(root, root + Vector3(side * 0.75, 0.45, -0.18), 0.5, 0.08, Vector3.BACK, 0.8)
		forge.beam(root + Vector3(side * 0.55, 0.3, -0.12), root + Vector3(side * 0.85, -0.85, -0.2), 0.5, 0.07, Vector3.BACK, 0.25)
