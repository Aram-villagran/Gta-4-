extends RefCounted
## The Plaza Hotel Pioneer Park: diecinueve niveles de ladrillo café Art Déco que
## se escalonan hasta una pirámide de teja verde a 75 m. Frente principal hacia +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Fuste := preload("res://scripts/corridor/pieces/plaza_hotel_fuste.gd")
const Base := preload("res://scripts/corridor/pieces/plaza_hotel_base.gd")

const FLOOR_H := 3.4
const PODIUM_TOP := 13.2
## Cuerpos sobre el basamento [centro x, frente, fondo, niveles]: el centro sube 14
## niveles y los costados bajan en escalones.
const BODIES: Array[Vector4] = [
	Vector4(0.0, 13.4, 22.0, 14.0), Vector4(-11.7, 10.0, 17.0, 11.0), Vector4(11.7, 10.0, 17.0, 11.0),
	Vector4(-19.4, 5.4, 13.0, 8.0), Vector4(19.4, 5.4, 13.0, 8.0),
]
const CROWN_Y := 60.8


static func build(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	if lod > 0:
		_far(forge, lod)
		return
	Base.build(forge)
	for i in BODIES.size():
		_body(forge, i)
	_crown(forge)
	forge.ambient(1.0)


static func build_boxes() -> PackedFloat32Array:
	var out := Base.boxes()
	for body in [BODIES[0], Vector4(0.0, 33.4, 17.0, 11.0), Vector4(0.0, 44.2, 13.0, 8.0)]:
		var height: float = body.w * FLOOR_H + 1.3
		out.append_array([body.x, PODIUM_TOP + height * 0.5, 0.0, body.y, height, body.z, 0.0])
	out.append_array([0.0, CROWN_Y + 3.3, 0.0, 10.4, 6.6, 13.0, 0.0])
	return out


## Un cuerpo: frentes completos y, a los lados, solo lo que asoma sobre el vecino.
static func _body(forge: Forge, index: int) -> void:
	var body := BODIES[index]
	var home := forge.xf
	var v := Vanos.new(forge, Forge.Layer.BRICK_TAN, Fuste.BRICK, index * 97)
	var top := PODIUM_TOP + body.w * FLOOR_H
	for turn: float in [0.0, PI]:
		forge.xf = Vanos.face(home, Vector3(body.x, 0.0, cos(turn) * body.z * 0.5), turn)
		Fuste.shaft(v, body.y, PODIUM_TOP, top, int(body.w), roundi(body.y / 2.65), turn == 0.0)
	for side: float in [-1.0, 1.0]:
		var hidden := 0
		if index == 0:
			hidden = 11
		elif signf(body.x) != side:
			continue
		elif index < 3:
			hidden = 8
		var turn := side * PI * 0.5
		forge.xf = Vanos.face(home, Vector3(body.x + side * body.y * 0.5, 0.0, 0.0), turn)
		var from := PODIUM_TOP + hidden * FLOOR_H
		if hidden > 0:
			v.masonry(0.8, 1.0)
			v.wall(-body.z * 0.5, PODIUM_TOP, body.z * 0.5, from)
		Fuste.shaft(v, body.z, from, top, int(body.w) - hidden, roundi(body.z / 2.9), false)
	forge.xf = home * Transform3D(Basis.IDENTITY, Vector3(body.x, 0.0, 0.0))
	Fuste.parapet(forge, body.y, body.z, top)
	forge.xf = home


## Remate: mirador de ventanas altas, tambor con contrafuertes y pirámide de teja.
static func _crown(forge: Forge) -> void:
	var home := forge.xf
	var v := Vanos.new(forge, Forge.Layer.BRICK_TAN, Fuste.BRICK, 7)
	v.lit = 0.95
	for i in 4:
		var wide := 10.4 if i % 2 == 0 else 13.0
		var out := 6.5 if i % 2 == 0 else 5.2
		forge.xf = Vanos.face(home, Basis(Vector3.UP, i * PI * 0.5) * Vector3(0.0, 0.0, out), i * PI * 0.5)
		Fuste.shaft(v, wide, CROWN_Y, CROWN_Y + 4.4, 1, 3 if i % 2 == 0 else 4, true)
	forge.xf = home
	var drum := CROWN_Y + 4.6
	forge.paint(Forge.Layer.ASHLAR, Fuste.STONE).ambient(0.8, 1.0)
	forge.box(Vector3(0.0, drum, 0.0), Vector3(11.0, 0.5, 13.6), "")
	forge.paint(Forge.Layer.BRICK_TAN, Fuste.BRICK).ambient(0.8, 1.0)
	forge.box(Vector3(0.0, drum + 1.2, 0.0), Vector3(9.0, 2.4, 9.0), "bt")
	forge.paint(Forge.Layer.ASHLAR, Fuste.STONE)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Fuste.pinnacle(forge, Vector3(x * 4.75, drum + 0.2, z * 4.75), 4.2)
			Fuste.pinnacle(forge, Vector3(x * 4.9, CROWN_Y + 3.0, z * 6.2), 3.4)
	forge.box(Vector3(0.0, drum + 2.45, 0.0), Vector3(10.2, 0.34, 10.2), "")
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.82, 0.55), Forge.Mode.LAMP, 0, 60).ambient(1.0)
	forge.box(Vector3(0.0, drum + 2.1, 0.0), Vector3(9.1, 0.14, 9.1), "tb")
	_pyramid(forge, drum + 2.6, 5.0, 75.6)


static func _pyramid(forge: Forge, y: float, half: float, top: float) -> void:
	forge.paint(Forge.Layer.ROOF_TILE, Color(0.24, 0.62, 0.50)).ambient(0.85, 1.0)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var neck := half * 0.72
		var bend := y + (top - y) * 0.2
		forge.quad(turn * Vector3(-half, y, half), turn * Vector3(half, y, half), turn * Vector3(neck, bend, neck), turn * Vector3(-neck, bend, neck))
		forge.tri(turn * Vector3(-neck, bend, neck), turn * Vector3(neck, bend, neck), Vector3(0.0, top, 0.0))
	forge.paint(Forge.Layer.SMOOTH, Color(0.35, 0.66, 0.55), Forge.Mode.METAL, 160, 120).ambient(1.0)
	forge.lathe(Vector3(0.0, top - 0.5, 0.0), PackedVector2Array([Vector2(0.45, 0.0), Vector2(0.2, 0.5), Vector2(0.34, 0.9), Vector2(0.05, 1.3), Vector2(0.0, 2.2)]), 8)


static func _brick_block(forge: Forge, center: Vector3, size: Vector3) -> void:
	Vanos.block(forge, Forge.Layer.BRICK_TAN, Fuste.BRICK, 27, 110, center, size)


static func _far(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.ASHLAR, Fuste.STONE, Forge.Mode.FACADE, 62, 200).ambient(0.6, 1.0)
	forge.box(Vector3(0.0, 3.2, 0.0), Vector3(Base.WIDE, 6.4, Base.DEEP), "bt")
	forge.ambient(0.85, 1.0)
	_brick_block(forge, Vector3(0.0, 9.9, 0.0), Vector3(Base.WIDE, 7.0, Base.DEEP))
	for i in (BODIES.size() if lod == 1 else 1):
		var body := BODIES[i]
		var height := body.w * FLOOR_H + 1.3
		_brick_block(forge, Vector3(body.x, PODIUM_TOP + height * 0.5, 0.0), Vector3(body.y, height, body.z))
	if lod == 2:
		_brick_block(forge, Vector3(0.0, PODIUM_TOP + 17.0, 0.0), Vector3(42.0, 34.0, 15.0))
	_brick_block(forge, Vector3(0.0, 63.3, 0.0), Vector3(10.4, 5.0, 13.0))
	if lod == 1:
		forge.paint(Forge.Layer.BRICK_TAN, Fuste.BRICK)
		forge.box(Vector3(0.0, 66.9, 0.0), Vector3(9.0, 2.2, 9.0), "bt")
		forge.paint(Forge.Layer.ASHLAR, Fuste.STONE)
		for x: float in [-6.4, -2.2, 2.2, 6.4]:
			for z: float in [-11.0, 11.0]:
				forge.box(Vector3(x, 38.0, z), Vector3(0.9, 49.0, 0.5), "bt")
		forge.box(Vector3(0.0, 13.4, 0.0), Vector3(Base.WIDE + 0.8, 0.5, Base.DEEP + 0.8), "b")
	forge.paint(Forge.Layer.ROOF_TILE, Color(0.24, 0.62, 0.50))
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		forge.tri(turn * Vector3(-5.0, 68.0, 5.0), turn * Vector3(5.0, 68.0, 5.0), Vector3(0.0, 76.2, 0.0))
