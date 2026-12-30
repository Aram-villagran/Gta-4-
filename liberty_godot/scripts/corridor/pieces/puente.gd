extends RefCounted
## Puente fronterizo de 140 m sobre el Río Bravo (eje en Z). Cinco claros de 28 m
## con trabes de concreto, banquetas de 2 m bajo malla y la placa del límite.
## La superficie de rodamiento (y = 0, |x| <= 8) la pone quien hace las calles.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const HALF_LENGTH := 70.0
const ROAD := 8.0
const EDGE := 10.0
const WALK_Y := 0.15
const BED := -5.0
const SPANS: Array[float] = [-70.0, -42.0, -14.0, 14.0, 42.0, 70.0]
const GIRDERS: Array[float] = [-8.6, -5.16, -1.72, 1.72, 5.16, 8.6]
const FENCE_H := 2.5
const PANEL := 2.5
const CONCRETE_TINT := Color(0.86, 0.84, 0.80)
const STEEL := Color(0.48, 0.52, 0.52)


static func build(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	if lod > 0:
		_far(forge, lod)
		return
	_deck(forge)
	for i in range(1, SPANS.size() - 1):
		_pier(forge, SPANS[i])
	for i in SPANS.size() - 1:
		_girders(forge, SPANS[i], SPANS[i + 1])
	for side: float in [-1.0, 1.0]:
		_abutment(forge, side)
		_parapet(forge, side)
		_mesh(forge, side)
		_boundary(forge, side)
	forge.ambient(1.0)


static func build_boxes() -> PackedFloat32Array:
	var length := HALF_LENGTH * 2.0
	var out := PackedFloat32Array([0.0, -0.3, 0.0, EDGE * 2.0, 0.6, length, 0.0])
	for side: float in [-1.0, 1.0]:
		out.append_array([side * 9.0, WALK_Y * 0.5, 0.0, 2.0, WALK_Y, length, 0.0])
		out.append_array([side * 8.15, 0.55, 0.0, 0.3, 1.1, length, 0.0])
		out.append_array([side * 9.92, 1.4, 0.0, 0.16, 2.8, length, 0.0])
	return out


## Losa vista por abajo, cantos y banquetas.
static func _deck(forge: Forge) -> void:
	var z := HALF_LENGTH
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT.darkened(0.15)).ambient(0.55, 0.55)
	forge.quad(Vector3(-EDGE, -0.3, -z), Vector3(EDGE, -0.3, -z), Vector3(EDGE, -0.3, z), Vector3(-EDGE, -0.3, z))
	for side: float in [-1.0, 1.0]:
		var x := side * EDGE
		forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT).ambient(0.8, 1.0)
		var s := z * side
		forge.quad(Vector3(x, -0.45, s), Vector3(x, -0.45, -s), Vector3(x, WALK_Y + 0.1, -s), Vector3(x, WALK_Y + 0.1, s))
		forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT.darkened(0.1)).ambient(0.6, 0.6)
		forge.box(Vector3(side * 9.75, -0.375, 0.0), Vector3(0.5, 0.15, z * 2.0), "tns" + ("e" if side > 0.0 else "w"))
		forge.paint(Forge.Layer.SIDEWALK, Color(0.9, 0.88, 0.85)).ambient(0.8, 0.8)
		forge.box(Vector3(side * 9.0, WALK_Y - 0.1, 0.0), Vector3(2.0, 0.2, z * 2.0), "bwe")
		# Junta metálica de dilatación sobre cada pila.
		forge.paint(Forge.Layer.SMOOTH, Color(0.25, 0.25, 0.26), Forge.Mode.METAL, 200, 120).ambient(0.9)
		for joint in SPANS:
			var end := clampf(joint, -z + 0.2, z - 0.2)
			forge.box(Vector3(side * 9.05, WALK_Y + 0.006, end), Vector3(1.6, 0.012, 0.22), "bwens")


## Trabes con patín inferior: el alma hundida da la sombra larga del costado.
static func _girders(forge: Forge, from: float, to: float) -> void:
	var length := to - from - 0.5
	var z := (from + to) * 0.5
	for x in GIRDERS:
		forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT).ambient(0.6, 0.35)
		forge.box(Vector3(x, -0.72, z), Vector3(0.24, 0.84, length), "bt")
		forge.ambient(0.65, 0.7)
		forge.box(Vector3(x, -1.32, z), Vector3(0.66, 0.36, length), "")
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT.darkened(0.12)).ambient(0.5, 0.35)
	for t: float in [-0.25, 0.25]:
		forge.box(Vector3(0.0, -0.75, z + length * t), Vector3(17.0, 0.7, 0.25), "tew")


## Pila de cuatro columnas sobre zapata, con cabezal de extremos en voladizo.
static func _pier(forge: Forge, z: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT)
	var shaft := PackedVector2Array([Vector2(0.95, 0.0), Vector2(0.95, 0.7), Vector2(0.62, 0.9), Vector2(0.62, 2.75)])
	for x: float in [-6.9, -2.3, 2.3, 6.9]:
		forge.ambient(0.35, 0.75)
		forge.lathe(Vector3(x, BED, z), shaft, 12)
	forge.ambient(0.6, 0.7)
	forge.box(Vector3(0.0, -1.85, z), Vector3(16.4, 0.7, 1.7), "t")
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * 8.2, -2.2, z)
		var b := Vector3(side * 9.7, -1.8, z)
		var d := Vector3(0.0, 0.0, 0.85 * side)
		var lift := Vector3(0.0, 0.3, 0.0)
		var up := Vector3(0.0, 0.7, 0.0)
		forge.quad(b + d, b - d, b - d + lift, b + d + lift)
		forge.quad(a - d, a + d, b + d, b - d) if side < 0.0 else forge.quad(a - d, b - d, b + d, a + d)
		for face: float in [-1.0, 1.0]:
			var n := Vector3(0.0, 0.0, 0.85 * face)
			var p := a if side * face > 0.0 else b
			var q := b if side * face > 0.0 else a
			forge.quad(p + n, q + n, q + n + (lift if q == b else up), p + n + (lift if p == b else up))
	forge.ambient(0.5, 0.5)
	for x in GIRDERS:
		forge.paint(Forge.Layer.SMOOTH, Color(0.12, 0.12, 0.12))
		forge.box(Vector3(x, -1.5, z), Vector3(0.5, 0.06, 1.0), "bt")


static func _abutment(forge: Forge, side: float) -> void:
	var z := side * (HALF_LENGTH - 0.45)
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT).ambient(0.4, 0.7)
	forge.box(Vector3(0.0, -1.4, z), Vector3(EDGE * 2.0 + 0.6, 2.2, 0.9))


## Parapeto con perfil de seguridad, pasamanos y luminarias hundidas en la cara
## peatonal, una cada 5 m.
static func _parapet(forge: Forge, side: float) -> void:
	var z := HALF_LENGTH * side
	var points: Array[Vector2] = [Vector2(7.98, 0.0), Vector2(8.06, 0.35), Vector2(8.12, 0.8), Vector2(8.3, 0.8), Vector2(8.3, WALK_Y)]
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT.lightened(0.2))
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		forge.ambient([0.5, 0.75, 1.0, 1.0][i], [0.75, 1.0, 1.0, 0.55][i])
		forge.quad(Vector3(a.x * side, a.y, -z), Vector3(a.x * side, a.y, z), Vector3(b.x * side, b.y, z), Vector3(b.x * side, b.y, -z))
	forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 200, 90).ambient(1.0)
	forge.box(Vector3(side * 8.2, 1.08, 0.0), Vector3(0.09, 0.07, HALF_LENGTH * 2.0), "ns")
	for i in 29:
		var at := -HALF_LENGTH + PANEL * 2.0 * i
		forge.box(Vector3(side * 8.2, 0.92, clampf(at, -69.9, 69.9)), Vector3(0.06, 0.26, 0.06), "tb")
	for i in 28:
		_lamp(forge, side, -HALF_LENGTH + 5.0 * i + 1.25)


static func _lamp(forge: Forge, side: float, z: float) -> void:
	var w := 0.45 * side
	forge.paint(Forge.Layer.SMOOTH, Color(0.2, 0.2, 0.21), Forge.Mode.METAL, 180, 110)
	forge.box(Vector3(side * 8.31, 0.6, z), Vector3(0.05, 0.05, 1.0), "b" + ("w" if side > 0.0 else "e"))
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.85, 0.62), Forge.Mode.LAMP, 0, 60)
	var x := side * 8.306
	forge.quad(Vector3(x, 0.44, z + w), Vector3(x, 0.44, z - w), Vector3(x, 0.575, z - w), Vector3(x, 0.575, z + w))


## Malla peatonal: postes con la punta doblada hacia adentro, hilos horizontales
## y varillas. Los hilos corren 28 m de un tirón para gastar pocos vértices.
static func _mesh(forge: Forge, side: float) -> void:
	var x := side * 9.92
	forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 200, 100).ambient(0.8, 1.0)
	for i in 57:
		var z := clampf(-HALF_LENGTH + PANEL * i, -69.92, 69.92)
		forge.box(Vector3(x, WALK_Y + FENCE_H * 0.5, z), Vector3(0.08, FENCE_H, 0.08), "tb")
		var top := Vector3(x, WALK_Y + FENCE_H - 0.04, z)
		_flat(forge, top, top + Vector3(-side * 0.58, 0.46, 0.0), Vector3(0.0, 0.05, 0.0))
	forge.box(Vector3(x, 1.15, 0.0), Vector3(0.07, 0.09, HALF_LENGTH * 2.0), "ns")
	forge.box(Vector3(x, WALK_Y + 0.12, 0.0), Vector3(0.06, 0.06, HALF_LENGTH * 2.0), "bns")
	for i in 13:
		_wire(forge, Vector3(x, WALK_Y + 0.28 + 0.18 * i, 0.0), side)
	for i in 4:
		_wire(forge, Vector3(x - side * 0.14 * (i + 1), WALK_Y + FENCE_H + 0.105 * (i + 1), 0.0), side)
	for i in 112:
		var z := -HALF_LENGTH + PANEL / 3.0 * (i + i / 2 + 1)
		var foot := Vector3(x, WALK_Y + 0.12, z)
		_flat(forge, foot, foot + Vector3(0.0, FENCE_H - 0.12, 0.0), Vector3(0.0, 0.0, 0.012 * side))


static func _wire(forge: Forge, middle: Vector3, side: float) -> void:
	var reach := Vector3(0.0, 0.0, HALF_LENGTH * side)
	_flat(forge, middle - reach, middle + reach, Vector3(0.0, 0.013, 0.0))


## Alambre plano de dos caras.
static func _flat(forge: Forge, from: Vector3, to: Vector3, half: Vector3) -> void:
	forge.quad(from - half, to - half, to + half, from + half)
	forge.quad(to - half, from - half, from + half, to + half)


## Placa del límite: mojonera de concreto a media altura con dos lápidas de
## bronce, una por país, y la línea amarilla que cruza la banqueta.
static func _boundary(forge: Forge, side: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.85, 0.6, 0.08)).ambient(1.0)
	forge.box(Vector3(side * 9.05, WALK_Y + 0.004, 0.0), Vector3(1.5, 0.008, 0.15), "bnswe")
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * 9.8, WALK_Y, 0.0))
	forge.paint(Forge.Layer.ASHLAR, Color(0.95, 0.92, 0.88)).ambient(0.5, 1.0)
	forge.box(Vector3(0.0, 1.0, -0.06), Vector3(4.3, 2.0, 0.24))
	forge.box(Vector3(0.0, 2.04, -0.05), Vector3(4.5, 0.1, 0.34), "")
	var south := "LÍMITE DE LOS/ESTADOS UNIDOS/MEXICANOS"
	var north := "BOUNDARY OF THE/UNITED STATES/OF AMERICA"
	_plaque(forge, -1.06, (south if side < 0.0 else north).split("/"))
	_plaque(forge, 1.06, (north if side < 0.0 else south).split("/"))
	forge.xf = home


static func _plaque(forge: Forge, x: float, lines: PackedStringArray) -> void:
	var home := forge.xf
	forge.paint(Forge.Layer.SMOOTH, Color(0.40, 0.27, 0.12), Forge.Mode.METAL, 210, 95).ambient(0.8, 1.0)
	forge.box(Vector3(x, 1.3, 0.07), Vector3(1.96, 1.0, 0.03), "bn")
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.80, 0.45), Forge.Mode.METAL, 200, 80).ambient(1.0)
	for i in lines.size():
		forge.xf = home * Transform3D(Basis.IDENTITY, Vector3(x, 1.52 - 0.27 * i, 0.09))
		Letras.write(forge, lines[i], 0.15, 0.026)
	forge.xf = home


static func _far(forge: Forge, lod: int) -> void:
	var length := HALF_LENGTH * 2.0
	forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT).ambient(0.6, 0.9)
	forge.box(Vector3(0.0, -0.88, 0.0), Vector3(EDGE * 2.0 - 1.4, 1.24, length), "t")
	for i in range(1, SPANS.size() - 1):
		if lod == 1:
			for x: float in [-6.9, -2.3, 2.3, 6.9]:
				forge.box(Vector3(x, -3.6, SPANS[i]), Vector3(1.2, 2.8, 1.2), "bt")
		forge.box(Vector3(0.0, -1.85, SPANS[i]), Vector3(19.4, 0.7, 1.7), "t")
	for side: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.CONCRETE, CONCRETE_TINT).ambient(0.9, 1.0)
		forge.box(Vector3(side * 9.0, WALK_Y - 0.3, 0.0), Vector3(2.0, 0.6, length), "")
		if lod == 1:
			forge.box(Vector3(side * 8.15, 0.45, 0.0), Vector3(0.3, 0.7, length), "bns")
			forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 200, 100)
			for y: float in [0.6, 1.2, 1.8, 2.4]:
				_wire(forge, Vector3(side * 9.92, y, 0.0), side)
