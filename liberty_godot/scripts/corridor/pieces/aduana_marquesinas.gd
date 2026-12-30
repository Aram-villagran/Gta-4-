extends RefCounted
## Marquesinas de las aduanas, 52 m de frente y claro libre de 6.3 m o más.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")

const HALF := 26.0
const COLUMN_Z := 7.4
## Medio perfil de la cubierta plegada [x, y, z del canto]: valle sobre cada línea
## de columnas y cresta sobre los carriles.
const FOLDS: Array[Vector3] = [
	Vector3(0.0, 6.7, 9.0), Vector3(5.4, 8.7, 10.2), Vector3(10.8, 6.7, 9.0), Vector3(14.3, 8.2, 10.0),
	Vector3(17.75, 6.7, 9.0), Vector3(20.6, 8.0, 9.9), Vector3(23.4, 6.7, 9.0), Vector3(26.0, 7.5, 9.6),
]
const COLUMNS: Array[float] = [0.0, 10.8, 17.75, 23.4]


static func folded(forge: Forge, lod: int) -> void:
	if lod == 2:
		forge.paint(Forge.Layer.CONCRETE, Color(0.97, 0.96, 0.93)).ambient(0.8, 1.0)
		forge.box(Vector3(0.0, 7.6, 0.0), Vector3(HALF * 2.0, 1.2, 19.0), "")
		return
	for side: float in [-1.0, 1.0]:
		for i in FOLDS.size() - 1:
			_plate(forge, FOLDS[i], FOLDS[i + 1], side, lod)
		if lod > 0:
			continue
		for x in COLUMNS:
			if x > 0.0 or side > 0.0:
				for z: float in [-COLUMN_Z, COLUMN_Z]:
					_tree(forge, Vector3(x * side, 0.2, z))
		_sign_panel(forge, side)


## Una placa inclinada: cara de arriba, plafón, cantos blancos y tira de luz.
static func _plate(forge: Forge, a: Vector3, b: Vector3, side: float, lod: int) -> void:
	var up := Vector3(0.0, 0.28, 0.0)
	var p := Vector3(a.x * side, a.y, a.z)
	var q := Vector3(b.x * side, b.y, b.z)
	if side < 0.0:
		var swap := p
		p = q
		q = swap
	var flip := Vector3(1.0, 1.0, -1.0)
	forge.paint(Forge.Layer.CONCRETE, Color(0.97, 0.96, 0.93)).ambient(1.0)
	forge.quad(p + up, q + up, q * flip + up, p * flip + up)
	# LAMP muy bajo: de noche el plafón recoge la luz de sus propias tiras.
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.94, 0.90), Forge.Mode.LAMP, 0, 3).ambient(0.6, 0.6)
	forge.quad(p * flip, q * flip, q, p)
	forge.paint(Forge.Layer.SMOOTH, Color(0.98, 0.97, 0.94)).ambient(0.95, 1.0)
	forge.quad(p, q, q + up, p + up)
	forge.quad(q * flip, p * flip, p * flip + up, q * flip + up)
	if b.x == HALF:
		var e := Vector3(b.x * side, b.y, b.z * side)
		forge.quad(e, e * flip, e * flip + up, e + up)
	if lod > 0:
		return
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.95, 0.82), Forge.Mode.LAMP, 0, 60)
	var down := Vector3(0.0, -0.02, 0.0)
	for z: float in [-5.0, 0.0, 5.0]:
		var s := p.lerp(q, 0.38) * Vector3(1.0, 1.0, 0.0) + down
		var t := p.lerp(q, 0.62) * Vector3(1.0, 1.0, 0.0) + down
		var n := Vector3(0.0, 0.0, z)
		var w := Vector3(0.0, 0.0, 0.18)
		forge.quad(s + n - w, t + n - w, t + n + w, s + n + w)


## Columna de concreto con cuatro ramas de acero que llegan al valle.
static func _tree(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.88, 0.86, 0.82)).ambient(0.5, 1.0)
	forge.lathe(at, PackedVector2Array([Vector2(0.34, 0.0), Vector2(0.24, 4.4), Vector2(0.3, 4.5), Vector2(0.0, 4.6)]), 14)
	forge.paint(Forge.Layer.SMOOTH, Color(0.93, 0.93, 0.92), Forge.Mode.METAL, 60, 100).ambient(1.0, 0.75)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			forge.beam(at + Vector3(0.1 * x, 4.4, 0.1 * z), at + Vector3(1.0 * x, 6.85, 1.5 * z), 0.16, 0.16, Vector3.BACK, 0.7)


## Bastidor de los dos rótulos: panel verde al frente y riel para las letras altas.
static func _sign_panel(forge: Forge, side: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.02, 0.24, 0.13)).ambient(0.85, 1.0)
	forge.box(Vector3(0.0, 7.2, side * 9.8), Vector3(9.4, 1.15, 0.22), "")
	forge.paint(Forge.Layer.SMOOTH, Color(0.35, 0.36, 0.38), Forge.Mode.METAL, 200, 110).ambient(0.8, 1.0)
	forge.box(Vector3(0.0, 8.86, side * 8.4), Vector3(12.4, 0.14, 0.3), "")
	for x: float in [-5.4, -2.7, 0.0, 2.7, 5.4]:
		var roof := lerpf(6.98, 8.95, absf(x) / 5.4)
		forge.box(Vector3(x, (roof + 8.8) * 0.5, side * 8.4), Vector3(0.12, 8.8 - roof + 0.1, 0.12), "bt")
		forge.beam(Vector3(x, 8.9, side * 8.2), Vector3(x, 10.6, side * 8.35), 0.08, 0.08, Vector3.RIGHT)
	for x: float in [-4.2, 4.2]:
		forge.box(Vector3(x, 7.6, side * 9.2), Vector3(0.12, 0.12, 1.2), "ns")


## Ala curva: lámina engargolada sobre dos armaduras, con banda azul al frente.
static func wing(forge: Forge, lod: int) -> void:
	var steps := 8 if lod == 0 else 4 if lod == 1 else 2
	for i in steps:
		var a := _curve(lerpf(-10.0, 10.0, float(i) / steps))
		var b := _curve(lerpf(-10.0, 10.0, float(i + 1) / steps))
		var x := Vector3(HALF, 0.0, 0.0)
		var up := Vector3(0.0, 0.25, 0.0)
		forge.paint(Forge.Layer.CORRUGATED, Color(0.80, 0.82, 0.84)).ambient(1.0)
		forge.quad(b - x + up, b + x + up, a + x + up, a - x + up)
		forge.paint(Forge.Layer.SMOOTH, Color(0.93, 0.93, 0.91), Forge.Mode.LAMP, 0, 3).ambient(0.55, 0.55)
		forge.quad(a - x, a + x, b + x, b - x)
		forge.paint(Forge.Layer.SMOOTH, Color(0.04, 0.13, 0.42)).ambient(1.0)
		forge.quad(b + x, a + x, a + x + up, b + x + up)
		forge.quad(a - x, b - x, b - x + up, a - x + up)
	for side: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.SMOOTH, Color(0.04, 0.13, 0.42)).ambient(0.85, 1.0)
		forge.box(Vector3(0.0, 7.5, side * 10.05), Vector3(HALF * 2.0 + 0.2, 2.0, 0.4), "")
		if lod == 0:
			_truss(forge, side)
			forge.paint(Forge.Layer.SMOOTH, Color(0.93, 0.93, 0.91)).ambient(1.0)
			for y: float in [6.52, 8.48]:
				forge.box(Vector3(0.0, y, side * 10.08), Vector3(HALF * 2.0 + 0.24, 0.1, 0.44), "")
			for x in COLUMNS:
				if x > 0.0 or side > 0.0:
					_pillar(forge, Vector3(x * side, 0.2, -COLUMN_Z))
					_pillar(forge, Vector3(x * side, 0.2, COLUMN_Z))


static func _curve(z: float) -> Vector3:
	return Vector3(0.0, 7.7 + 1.5 * cos(z / 10.0 * PI * 0.5), z)


static func _truss(forge: Forge, side: float) -> void:
	var z := side * COLUMN_Z
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.94), Forge.Mode.METAL, 60, 110).ambient(0.7, 0.8)
	for y: float in [6.95, 8.3]:
		forge.box(Vector3(0.0, y, z), Vector3(HALF * 2.0 - 0.6, 0.16, 0.16), "")
	for i in 28:
		var x := -25.2 + 1.8 * i
		var rise := i % 2 == 0
		var from := Vector3(x, 7.0 if rise else 8.25, z)
		forge.beam(from, from + Vector3(1.8, 1.25 if rise else -1.25, 0.0), 0.09, 0.09, Vector3.BACK)
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.97, 1.0), Forge.Mode.LAMP, 0, 60).ambient(1.0)
	for x: float in [3.25, 6.75, 14.7, 20.6]:
		for sign: float in [-1.0, 1.0]:
			forge.box(Vector3(x * sign, 6.86, side * 3.6), Vector3(0.36, 0.1, 5.0), "t")


## Pilar de ladrillo con base y remate de piedra, y dos tubos hasta la armadura.
static func _pillar(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.ASHLAR, Color(0.92, 0.88, 0.80)).ambient(0.5, 0.9)
	forge.box(at + Vector3(0.0, 0.25, 0.0), Vector3(1.05, 0.5, 1.05))
	forge.paint(Forge.Layer.BRICK_RED, Color(1.0, 0.92, 0.85)).ambient(0.8, 1.0)
	forge.box(at + Vector3(0.0, 1.6, 0.0), Vector3(0.86, 2.2, 0.86), "bt")
	forge.paint(Forge.Layer.ASHLAR, Color(0.92, 0.88, 0.80)).ambient(0.8, 1.0)
	forge.box(at + Vector3(0.0, 2.8, 0.0), Vector3(1.05, 0.22, 1.05), "")
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.94), Forge.Mode.METAL, 60, 110)
	for x: float in [-0.22, 0.22]:
		forge.lathe(at + Vector3(x, 2.9, 0.0), PackedVector2Array([Vector2(0.1, 0.0), Vector2(0.1, 4.0)]), 8)
