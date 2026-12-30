extends RefCounted
## Basamento del Plaza Hotel: planta baja de cantera con arquería, dos niveles de
## ladrillo, cornisas, marquesina con rótulo y la banqueta perimetral.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Fuste := preload("res://scripts/corridor/pieces/plaza_hotel_fuste.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const WIDE := 46.0
const DEEP := 34.0
const GROUND_TOP := 6.2
const TOP := 13.2
## Dos centímetros sobre el piso de la manzana para que los planos no se peleen.
const PAD := 0.17


static func build(forge: Forge) -> void:
	var home := forge.xf
	forge.paint(Forge.Layer.SIDEWALK, Color(0.92, 0.88, 0.82)).ambient(1.0)
	forge.box(Vector3(0.0, PAD * 0.5, 2.0), Vector3(56.0, PAD, 50.0))
	for i in 4:
		var wide := WIDE if i % 2 == 0 else DEEP
		var out := (DEEP if i % 2 == 0 else WIDE) * 0.5
		forge.xf = Vanos.face(home, Basis(Vector3.UP, i * PI * 0.5) * Vector3(0.0, 0.0, out), i * PI * 0.5)
		_ground(forge, wide, i)
		var v := Vanos.new(forge, Forge.Layer.BRICK_TAN, Fuste.BRICK, 31 * i)
		Fuste.shaft(v, wide, GROUND_TOP + 0.3, TOP - 0.3, 2, 14 if i % 2 == 0 else 10, i == 0)
	forge.xf = home
	_cornices(forge)
	_marquee(forge)


static func boxes() -> PackedFloat32Array:
	return PackedFloat32Array([
		0.0, PAD * 0.5, 2.0, 56.0, PAD, 50.0, 0.0,
		0.0, TOP * 0.5 + 0.6, 0.0, WIDE, TOP + 1.2, DEEP, 0.0,
		0.0, 5.0, DEEP * 0.5 + 2.0, 19.0, 0.9, 4.0, 0.0,
	])


## Arquería de escaparates al frente y costados, y vanos de servicio atrás.
static func _ground(forge: Forge, wide: float, face: int) -> void:
	var v := Vanos.new(forge, Forge.Layer.ASHLAR, Fuste.STONE, 53 * face)
	v.lit = 1.0
	v.depth = 0.7
	var holes := PackedFloat32Array()
	if face == 2:
		v.row(-wide * 0.5, wide * 0.5, 0.0, GROUND_TOP, PackedFloat32Array([-16.0, 3.4, -8.0, 1.4, 0.0, 5.0, 8.0, 1.4, 16.0, 3.4]), PAD, 3.4, 0.55)
	else:
		var count := 7 if face == 0 else 5
		for i in count:
			holes.append_array([(i - (count - 1) * 0.5) * wide / count, 4.2])
		v.arcade(-wide * 0.5, wide * 0.5, 0.0, GROUND_TOP, holes, 3.1)
	for i in range(0, holes.size(), 2):
		forge.paint(Forge.Layer.SMOOTH, Color(0.28, 0.20, 0.10), Forge.Mode.METAL, 190, 110)
		v.bars(holes[i] - 2.1, holes[i] + 2.1, PAD, 3.1, 3, 1, 0.1)
		forge.ambient(0.8)
		v.wall(holes[i] - 2.1, 3.02, holes[i] + 2.1, 3.2, -0.62)
		forge.paint(Forge.Layer.ASHLAR, Fuste.STONE.darkened(0.1)).ambient(0.9, 1.0)
		forge.box(Vector3(holes[i], 5.42, 0.06), Vector3(0.5, 0.7, 0.24), "n")
		# Zócalo entre arcos, interrumpido en los accesos.
		forge.ambient(0.5, 0.9)
		var pitch := wide / (holes.size() / 2)
		forge.box(Vector3(holes[i] + pitch * 0.5, 0.45, 0.03), Vector3(pitch - 4.2 if i < holes.size() - 2 else 0.01, 0.9, 0.16), "nb")


static func _cornices(forge: Forge) -> void:
	for band: Vector4 in [Vector4(GROUND_TOP + 0.12, 0.36, 0.5, 0.0), Vector4(GROUND_TOP - 0.3, 0.14, 0.2, 0.0), Vector4(TOP + 0.02, 0.5, 0.7, 0.0), Vector4(TOP - 0.4, 0.2, 0.3, 0.0)]:
		forge.paint(Forge.Layer.ASHLAR, Fuste.STONE).ambient(0.75, 1.0)
		forge.box(Vector3(0.0, band.x, 0.0), Vector3(WIDE + band.z, band.y, DEEP + band.z), "")
	Fuste.parapet(forge, WIDE, DEEP, TOP + 0.1)


## Marquesina de bronce sobre los tres arcos del acceso, con focos y rótulo.
static func _marquee(forge: Forge) -> void:
	var front := DEEP * 0.5
	forge.paint(Forge.Layer.SMOOTH, Color(0.30, 0.22, 0.12), Forge.Mode.METAL, 190, 110).ambient(0.8, 1.0)
	forge.box(Vector3(0.0, 5.0, front + 2.0), Vector3(19.0, 0.9, 4.0), "n")
	forge.paint(Forge.Layer.SMOOTH, Color(0.85, 0.66, 0.30), Forge.Mode.METAL, 210, 80)
	for y: float in [4.6, 5.42]:
		forge.box(Vector3(0.0, y, front + 2.02), Vector3(19.2, 0.1, 4.1), "n")
	for x: float in [-8.6, -3.0, 3.0, 8.6]:
		forge.beam(Vector3(x, 5.4, front + 3.7), Vector3(x, 8.4, front + 0.1), 0.08, 0.08, Vector3.RIGHT)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.86, 0.60), Forge.Mode.LAMP, 0, 90).ambient(1.0)
	for x in 9:
		for z in 2:
			forge.box(Vector3(-8.4 + x * 2.1, 4.52, front + 1.2 + z * 1.7), Vector3(0.4, 0.02, 0.4), "tnswe")
	var home := forge.xf
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.84, 0.55), Forge.Mode.LAMP, 0, 45)
	forge.xf = home * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.72, front + 4.02))
	Letras.write(forge, "PLAZA HOTEL", 0.58, 0.1)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.16, 0.10), Forge.Mode.NEON, 0, 22)
	for turn: float in [0.0, PI]:
		forge.xf = home * Transform3D(Basis(Vector3.UP, turn), Vector3(0.0, 61.05, cos(turn) * 11.06))
		Letras.write(forge, "PLAZA HOTEL", 0.8, 0.14)
	forge.xf = home
