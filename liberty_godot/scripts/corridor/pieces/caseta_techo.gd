extends RefCounted
## Techumbre de la caseta: bóveda metálica rebajada de 42 m con canto iluminado, sobre
## columnas tubulares en Y plantadas en las isletas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")

const HALF := 21.0
const DEEP := 8.5
const EDGE := 6.9
const RISE := 2.3
const THICK := 0.34
const SKIN := Color(0.93, 0.93, 0.91)
const BAND := Color(0.08, 0.30, 0.27)
const GLOW := Color(0.62, 1.0, 0.90)
const RIBS: Array[float] = [-4.4, 4.4]


## Intradós de la bóveda en x.
static func under(x: float) -> float:
	return EDGE + RISE * (1.0 - pow(x / HALF, 2.0))


static func build(forge: Forge, lod: int) -> void:
	var count := 28 if lod == 0 else 8
	for i: int in count:
		_slice(forge, lerpf(-HALF, HALF, float(i) / count), lerpf(-HALF, HALF, float(i + 1) / count), lod)
	for end: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.SMOOTH, SKIN, Forge.Mode.METAL, 60, 110).ambient(0.8, 1.0)
		forge.box(Vector3(end * HALF, EDGE + 0.17, 0.0), Vector3(0.16, 0.7, DEEP * 2.0 + 0.3), "")
	for x: float in [0.0, 11.35, -11.35]:
		for z: float in RIBS:
			_column(forge, Vector3(x, 0.15, z), lod)
	if lod == 0:
		for side: float in [-1.0, 1.0]:
			_gantry(forge, side)
	for side: float in [-1.0, 1.0]:
		_title(forge, side, lod)


## Rebanada de bóveda: lámina, plafón, cantos y las dos líneas de luz.
static func _slice(forge: Forge, x0: float, x1: float, lod: int) -> void:
	var a := under(x0)
	var b := under(x1)
	forge.paint(Forge.Layer.CORRUGATED, SKIN).ambient(1.0, 1.0)
	forge.quad(Vector3(x0, a + THICK, DEEP), Vector3(x1, b + THICK, DEEP), Vector3(x1, b + THICK, -DEEP), Vector3(x0, a + THICK, -DEEP))
	forge.paint(Forge.Layer.SMOOTH, SKIN, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.quad(Vector3(x0, a, -DEEP), Vector3(x1, b, -DEEP), Vector3(x1, b, DEEP), Vector3(x0, a, DEEP))
	for side: float in [-1.0, 1.0]:
		var z := side * (DEEP + 0.14)
		forge.paint(Forge.Layer.SMOOTH, SKIN, Forge.Mode.PAINT).ambient(0.85, 1.0)
		_strip(forge, x0, x1, 0.28, 0.86, z, side)
		forge.paint(Forge.Layer.SMOOTH, BAND, Forge.Mode.PAINT)
		_strip(forge, x0, x1, -0.24, 0.12, z, side)
		forge.paint(Forge.Layer.SMOOTH, GLOW, Forge.Mode.NEON, 0, 40)
		_strip(forge, x0, x1, 0.12, 0.28, z, side)
		if lod > 0:
			continue
		forge.paint(Forge.Layer.SMOOTH, SKIN).ambient(0.7, 0.7)
		_lip(forge, x0, x1, 0.86, side, true)
		_lip(forge, x0, x1, -0.24, side, false)
	if lod == 0:
		_ribs(forge, x0, x1)


static func _strip(forge: Forge, x0: float, x1: float, low: float, high: float, z: float, side: float) -> void:
	var l := x0 if side > 0.0 else x1
	var r := x1 if side > 0.0 else x0
	forge.quad(Vector3(l, under(l) + low, z), Vector3(r, under(r) + low, z), Vector3(r, under(r) + high, z), Vector3(l, under(l) + high, z))


## Canto horizontal que da grueso a la cenefa, arriba o abajo.
static func _lip(forge: Forge, x0: float, x1: float, rise: float, side: float, up: bool) -> void:
	var near := side * (DEEP + 0.14)
	var far := side * (DEEP - 0.14)
	var south := maxf(near, far) if up else minf(near, far)
	var north := minf(near, far) if up else maxf(near, far)
	forge.quad(Vector3(x0, under(x0) + rise, south), Vector3(x1, under(x1) + rise, south),
		Vector3(x1, under(x1) + rise, north), Vector3(x0, under(x0) + rise, north))


## Costillas de acero que siguen el arco y plafones de luz sobre los carriles.
static func _ribs(forge: Forge, x0: float, x1: float) -> void:
	Kit.steel(forge, SKIN)
	for z: float in RIBS:
		forge.beam(Vector3(x0, under(x0) - 0.16, z), Vector3(x1, under(x1) - 0.16, z), 0.22, 0.34)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.97, 0.90), Forge.Mode.NEON, 0, 60).ambient(1.0, 1.0)
	var x := (x0 + x1) * 0.5
	for z: float in [-6.6, -2.2, 2.2, 6.6]:
		var y := under(x) - 0.04
		forge.quad(Vector3(x - 0.55, y, z - 0.16), Vector3(x + 0.55, y, z - 0.16), Vector3(x + 0.55, y, z + 0.16), Vector3(x - 0.55, y, z + 0.16))


static func _column(forge: Forge, at: Vector3, lod: int) -> void:
	var fork := 4.3
	Kit.steel(forge, SKIN)
	forge.lathe(at, PackedVector2Array([Vector2(0.42, 0.0), Vector2(0.42, 0.18), Vector2(0.25, 0.24), Vector2(0.21, fork)]), 14 if lod == 0 else 5)
	for side: float in [-1.0, 1.0]:
		var x := at.x + side * 2.4
		Kit.tube(forge, at + Vector3(0.0, fork - 0.15, 0.0), Vector3(x, under(x) - 0.3, at.z), 0.13, 9 if lod == 0 else 4)


## Larguero recto que carga semáforos y tableros de cada carril de llegada.
static func _gantry(forge: Forge, side: float) -> void:
	var z := side * 7.35
	Kit.steel(forge, SKIN)
	for y: float in [6.06, 7.06]:
		Kit.tube(forge, Vector3(side * 1.2, y, z), Vector3(side * 17.4, y, z), 0.06)
	for i: int in 7:
		var x := side * (1.2 + i * 2.7)
		forge.beam(Vector3(x, 6.06, z), Vector3(x, under(x), z), 0.07, 0.07)
		if i < 6:
			forge.beam(Vector3(x, 6.06, z), Vector3(x + side * 2.7, 7.06, z), 0.05, 0.05)


static func _title(forge: Forge, side: float, lod: int) -> void:
	var y := EDGE + RISE + 1.15
	var z := side * (DEEP - 0.5)
	if lod > 0:
		forge.paint(Forge.Layer.SMOOTH, GLOW.lerp(Color.WHITE, 0.7), Forge.Mode.NEON, 0, 18).ambient(1.0, 1.0)
		forge.box(Vector3(0.0, y + 0.55, z), Vector3(14.0, 0.7, 0.16), "b")
		return
	Kit.steel(forge)
	for rise: float in [0.25, 0.85]:
		Kit.tube(forge, Vector3(-8.2, y + rise, z - side * 0.16), Vector3(8.2, y + rise, z - side * 0.16), 0.045, 6)
	for i: int in 9:
		var x := -8.0 + i * 2.0
		forge.beam(Vector3(x, under(x) + THICK, z - side * 0.2), Vector3(x, y + 0.9, z - side * 0.2), 0.07, 0.07)
		forge.beam(Vector3(x, under(x) + THICK, z - side * 1.4), Vector3(x, y + 0.6, z - side * 0.2), 0.05, 0.05)
	Kit.sign_letters(forge, "CASETA SACRAMENTO", Vector3(0.0, y, z), 1.15, 0.0 if side > 0.0 else PI, Color(1.0, 0.96, 0.86))


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for x: float in [0.0, 11.35, -11.35]:
		for z: float in RIBS:
			out.append_array([x, 2.4, z, 0.5, 4.6, 0.5, 0.0])
	return out
