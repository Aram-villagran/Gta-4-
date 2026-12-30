extends RefCounted
## Edificio de servicios de la caseta: oficina y sanitarios de un nivel con pórtico,
## al oriente de la carretera y con el frente hacia ella.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")

const AT := Vector3(33.0, 0.0, 0.0)
const SIZE := Vector3(17.0, 4.3, 8.0)
const PORCH := 3.0
const DECK := 0.15
const WALL := Color(0.90, 0.84, 0.72)
const TRIM := Color(0.08, 0.30, 0.27)


static func build(forge: Forge, lod: int) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, -PI * 0.5), AT)
	if lod > 0:
		forge.paint(Forge.Layer.STUCCO, WALL).ambient(0.6, 1.0)
		forge.box(Vector3(0.0, SIZE.y * 0.5, 0.0), SIZE)
		if lod == 1:
			forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.7, 1.0)
			forge.box(Vector3(0.0, 3.2, SIZE.z * 0.5 + PORCH * 0.5), Vector3(SIZE.x + 0.6, 0.3, PORCH), "")
		forge.xf = home
		return
	_deck(forge)
	_walls(forge, forge.xf)
	_roof(forge)
	_porch(forge)
	forge.xf = home


## Andador de concreto que llega hasta la orilla del asfalto.
static func _deck(forge: Forge) -> void:
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.7, 1.0)
	forge.box(Vector3(0.0, DECK * 0.5, 3.25), Vector3(SIZE.x + 5.0, DECK, 19.5))
	forge.paint(Forge.Layer.CONCRETE, Kit.YELLOW, Forge.Mode.PAINT).ambient(0.7, 1.0)
	forge.box(Vector3(0.0, 0.08, 13.03), Vector3(SIZE.x + 5.0, 0.162, 0.14), "bn")


static func _walls(forge: Forge, frame: Transform3D) -> void:
	var half := SIZE * 0.5
	var v := Vanos.new(forge, Forge.Layer.STUCCO, WALL, 11)
	v.depth = 0.22
	v.lit = 0.8
	var faces: Array[Array] = [
		[Vector3(0.0, DECK, half.z), 0.0, half.x, [-6.3, 1.7, -3.9, 1.7, 3.7, 1.7, 6.3, 1.7]],
		[Vector3(0.0, DECK, -half.z), PI, half.x, [-5.5, 1.2, 0.0, 1.2, 5.5, 1.2]],
		[Vector3(half.x, DECK, 0.0), PI * 0.5, half.z, [0.0, 1.8]],
		[Vector3(-half.x, DECK, 0.0), -PI * 0.5, half.z, [0.0, 1.8]],
	]
	for part: Array in faces:
		forge.xf = Vanos.face(frame, part[0], part[1])
		var holes := PackedFloat32Array(part[3])
		var top := SIZE.y - DECK
		v.row(-part[2], part[2], 0.0, top, holes, 1.0, 2.35, 0.55)
		forge.paint(Forge.Layer.SMOOTH, TRIM)
		for i: int in range(0, holes.size(), 2):
			v.bars(holes[i] - holes[i + 1] * 0.5, holes[i] + holes[i + 1] * 0.5, 1.0, 2.35, 3, 1)
			forge.ambient(0.9, 1.0)
			forge.box(Vector3(holes[i], 0.95, 0.05), Vector3(holes[i + 1] + 0.24, 0.1, 0.14), "n")
		# Rodapié y cornisa corridos: el muro no nace ni termina en un filo seco.
		forge.paint(Forge.Layer.STUCCO, TRIM).ambient(0.5, 0.9)
		forge.box(Vector3(0.0, 0.3, 0.02), Vector3(part[2] * 2.0 + 0.08, 0.6, 0.04), "bn")
		forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.7, 1.0)
		forge.box(Vector3(0.0, top - 0.62, 0.09), Vector3(part[2] * 2.0 + 0.36, 0.14, 0.18), "n")
		forge.box(Vector3(0.0, top + 0.04, 0.04), Vector3(part[2] * 2.0 + 0.2, 0.16, 0.34), "")
	forge.xf = frame


static func _roof(forge: Forge) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.66, 0.40, 0.32)).ambient(0.7, 0.7)
	forge.box(Vector3(0.0, SIZE.y - 0.6, 0.0), Vector3(SIZE.x, 0.1, SIZE.z), "bnswe")
	forge.paint(Forge.Layer.STUCCO, WALL).ambient(0.6, 0.9)
	for side: float in [-1.0, 1.0]:
		forge.box(Vector3(0.0, SIZE.y - 0.3, side * (SIZE.z * 0.5 - 0.12)), Vector3(SIZE.x, 0.6, 0.02), "bt" + ("s" if side > 0.0 else "n"))
		forge.box(Vector3(side * (SIZE.x * 0.5 - 0.12), SIZE.y - 0.3, 0.0), Vector3(0.02, 0.6, SIZE.z), "bt" + ("e" if side > 0.0 else "w"))
	Remates.tinaco(forge, Vector3(5.6, SIZE.y - 0.55, -2.0), true)
	Remates.clima(forge, Vector3(-3.0, SIZE.y - 0.55, -1.0))
	Remates.antena(forge, Vector3(-7.4, SIZE.y - 0.55, -2.8), 7.0)


## Pórtico con seis columnas, puertas, bancas y rótulos.
static func _porch(forge: Forge) -> void:
	var z := SIZE.z * 0.5
	forge.paint(Forge.Layer.CONCRETE, Color(0.92, 0.90, 0.85)).ambient(0.6, 1.0)
	forge.box(Vector3(0.0, 3.22, z + PORCH * 0.5), Vector3(SIZE.x + 0.5, 0.26, PORCH + 0.3), "")
	forge.paint(Forge.Layer.SMOOTH, TRIM).ambient(0.9, 1.0)
	forge.box(Vector3(0.0, 3.16, z + PORCH + 0.18), Vector3(SIZE.x + 0.56, 0.44, 0.06), "")
	for i: int in 6:
		var x := lerpf(-SIZE.x * 0.5 + 0.2, SIZE.x * 0.5 - 0.2, i / 5.0)
		forge.paint(Forge.Layer.CONCRETE, Color(0.92, 0.90, 0.85)).ambient(0.55, 1.0)
		forge.lathe(Vector3(x, DECK, z + PORCH - 0.25), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.24, 0.3), Vector2(0.15, 0.36),
			Vector2(0.14, 2.6), Vector2(0.22, 2.75), Vector2(0.22, 2.95)]), 12)
	for door: Vector2 in [Vector2(-1.3, 1.0), Vector2(1.2, 1.0)]:
		forge.paint(Forge.Layer.SMOOTH, TRIM).ambient(0.6, 1.0)
		forge.box(Vector3(door.x, DECK + 1.1, z + 0.05), Vector3(door.y + 0.24, 2.2, 0.1), "bn")
		forge.paint(Forge.Layer.SMOOTH, Color(0.42, 0.52, 0.55), Forge.Mode.GLASS, 90, 255)
		forge.box(Vector3(door.x, DECK + 1.35, z + 0.1), Vector3(door.y, 1.4, 0.02), "bntwe")
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
	Kit.text(forge, "OFICINA    SANITARIOS", Vector3(0.0, 3.02, z + PORCH + 0.23), 0.28, 0.05)
	forge.paint(Forge.Layer.SMOOTH, Color(0.46, 0.32, 0.20)).ambient(0.6, 1.0)
	for x: float in [-5.0, 5.0]:
		forge.box(Vector3(x, 0.6, z + 0.6), Vector3(1.9, 0.07, 0.45), "")
		forge.box(Vector3(x, 0.38, z + 0.6), Vector3(1.5, 0.4, 0.08), "bt")
	Kit.lamp_post(forge, Vector3(-9.8, DECK, 10.6), 7.5)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array([AT.x - 3.25, DECK * 0.5, 0.0, 19.5, DECK, SIZE.x + 5.0, 0.0])
	out.append_array([AT.x, SIZE.y * 0.5, 0.0, SIZE.z, SIZE.y, SIZE.x, 0.0])
	return out
