extends RefCounted
## Quiosco de la Plaza de Armas: basamento octagonal de cantera con escalinata al sur,
## columnas y barandal de hierro forjado, y techo ochavado de doble curva con linternilla.
## Origen en el centro, a nivel de calle.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")

const GROUND := 0.17
const DECK := 1.07
const REACH := 4.25
const EAVE := 4.55
const RISER := 0.15
const TREAD := 0.32
const IRON := Color(0.10, 0.19, 0.15)
const ZINC := Color(0.42, 0.50, 0.47)


static func build(forge: Forge) -> void:
	var frame := forge.xf
	_base(forge)
	var half := REACH * tan(PI * 0.125)
	for i in 8:
		forge.xf = frame * Transform3D(Basis(Vector3.UP, PI * 0.25 * i), Vector3.ZERO)
		_iron(forge)
		Kit.turned(forge, Vector3(half, DECK, REACH), PackedVector2Array([Vector2(0.17, 0), Vector2(0.16, 0.28), Vector2(0.085, 0.36), Vector2(0.075, 1.9), Vector2(0.12, 2.0), Vector2(0.065, 2.1), Vector2(0.065, 3.0), Vector2(0.17, 3.22)]), 6)
		if i > 0:
			_railing(forge, half)
		_brackets(forge, half)
		_fringe(forge)
	forge.xf = frame
	_roof(forge)


static func _iron(forge: Forge) -> void:
	forge.paint(Kit.L.SMOOTH, IRON, Kit.M.METAL, 70, 120)
	forge.ambient(0.8, 1.0)


static func _base(forge: Forge) -> void:
	forge.paint(Kit.L.ASHLAR, Kit.WALL)
	forge.ambient(0.6, 1.0)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(4.75, GROUND), Vector2(4.75, 0.4), Vector2(4.6, 0.46), Vector2(4.6, 0.9)]))
	Kit.carved(forge)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(4.6, 0.9), Vector2(4.74, 0.96), Vector2(4.74, DECK), Vector2(4.1, DECK)]))
	forge.paint(Kit.L.SIDEWALK, Color(0.95, 0.78, 0.70))
	forge.ambient(0.8, 0.8)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(4.1, DECK), Vector2(0, DECK)]))
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	for k in 5:
		var top := DECK - RISER * (k + 1)
		forge.box(Vector3(0, (GROUND + top) * 0.5, 4.74 + TREAD * (k + 0.5)), Vector3(2.4, top - GROUND, TREAD), "bnew")
	for side: float in [-1.0, 1.0]:
		forge.beam(Vector3(side * 1.33, DECK - 0.1, 4.7), Vector3(side * 1.33, 0.25, 6.2), 0.26, 0.5)
		forge.box(Vector3(side * 1.33, 0.55, 6.3), Vector3(0.4, 0.76, 0.4), "bt")
		Kit.frustum(forge, Vector3(side * 1.33, 0.93, 6.3), Vector2(0.24, 0.24), Vector2(0.02, 0.02), 0.3)


## Barandal de un lado: pasamanos, solera baja y balaustres planos vistos por ambas caras.
static func _railing(forge: Forge, half: float) -> void:
	forge.box(Vector3(0, DECK + 0.95, REACH), Vector3(half * 2.0, 0.06, 0.09), "ew")
	forge.box(Vector3(0, DECK + 0.14, REACH), Vector3(half * 2.0, 0.04, 0.05), "ewb")
	for i in 9:
		var x := half * (-0.8 + 0.2 * i)
		var wide := 0.05 if i % 2 == 0 else 0.022
		_bar(forge, Vector3(x, DECK + 0.14, REACH), Vector3(x, DECK + 0.93, REACH), Vector3(wide, 0, 0))


## Solera plana entre dos puntos, con cara al frente y al revés.
static func _bar(forge: Forge, a: Vector3, b: Vector3, half: Vector3) -> void:
	forge.quad(a - half, a + half, b + half, b - half)
	forge.quad(a + half, a - half, b - half, b + half)


## Ménsulas curvas que arrancan de cada columna y sostienen la viga, con su aro central.
static func _brackets(forge: Forge, half: float) -> void:
	for side: float in [-1.0, 1.0]:
		var last := Vector3(side * (half - 0.08), 3.25, REACH)
		for k in 4:
			var angle := PI * 0.5 * (k + 1) / 4.0
			var next := Vector3(side * (half - 0.08 - 1.0 * (1.0 - cos(angle))), 3.25 + 1.0 * sin(angle), REACH)
			var lean := (next - last).cross(Vector3.BACK).normalized() * 0.035
			_bar(forge, last, next, lean)
			last = next
	for k in 6:
		var a := Vector3(cos(TAU * k / 6.0), sin(TAU * k / 6.0), 0) * 0.17
		var b := Vector3(cos(TAU * (k + 1) / 6.0), sin(TAU * (k + 1) / 6.0), 0) * 0.17
		var mid := Vector3(0, 4.07, REACH)
		_bar(forge, mid + a, mid + b, (a + b).normalized() * 0.02)


## Cenefa calada del alero: picos de lámina colgantes.
static func _fringe(forge: Forge) -> void:
	var reach := 5.24
	var step := reach * tan(PI * 0.125) * 2.0 / 7.0
	for i in 7:
		var x := step * (i - 3.5)
		var tip := Vector3(x + step * 0.5, EAVE - 0.24, reach)
		var a := Vector3(x, EAVE + 0.01, reach)
		var b := Vector3(x + step, EAVE + 0.01, reach)
		forge.tri(a, tip, b)
		forge.tri(b, tip, a)


static func _roof(forge: Forge) -> void:
	_iron(forge)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(4.12, 4.52), Vector2(4.12, 4.25), Vector2(4.38, 4.25), Vector2(4.38, 4.52)]))
	# Plafón de duela clara que de noche recoge la luz del farol central.
	forge.paint(Kit.L.SMOOTH, Color(0.90, 0.80, 0.62), Kit.M.LAMP, 0, 3)
	forge.ambient(0.7, 0.7)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(0, 4.75), Vector2(5.25, EAVE)]))
	forge.paint(Kit.L.SMOOTH, Color(1.0, 0.88, 0.68), Kit.M.LAMP, 0, 13)
	Kit.turned(forge, Vector3(0, 4.15, 0), PackedVector2Array([Vector2(0.02, 0), Vector2(0.17, 0.12), Vector2(0.19, 0.3), Vector2(0.05, 0.55)]), 8)
	forge.paint(Kit.L.SMOOTH, ZINC, Kit.M.METAL, 50, 130)
	forge.ambient(0.95, 1.0)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(5.25, EAVE), Vector2(5.25, 4.68), Vector2(4.5, 5.12), Vector2(3.35, 5.46), Vector2(2.2, 5.95), Vector2(1.4, 6.7), Vector2(1.2, 6.85), Vector2(0.86, 6.85)]))
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(0.86, 7.36), Vector2(1.16, 7.36), Vector2(1.16, 7.44), Vector2(0.9, 7.8), Vector2(0.4, 8.1), Vector2(0.07, 8.6)]))
	forge.paint(Kit.L.SMOOTH, Color(1.0, 0.84, 0.60), Kit.M.LAMP, 0, 7)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(0.86, 6.85), Vector2(0.86, 7.36)]))
	_iron(forge)
	Kit.turned(forge, Vector3(0, 8.5, 0), PackedVector2Array([Vector2(0.07, 0), Vector2(0.17, 0.16), Vector2(0.05, 0.32), Vector2(0.03, 0.75), Vector2(0.0, 1.0)]), 6)


static func far(forge: Forge, columns: bool) -> void:
	forge.paint(Kit.L.ASHLAR, Kit.WALL)
	forge.ambient(0.8, 1.0)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(4.7, GROUND), Vector2(4.7, DECK)]))
	if columns:
		_iron(forge)
		for corner in Kit.octagon(REACH):
			Kit.turned(forge, Vector3(corner.x, DECK, corner.y), PackedVector2Array([Vector2(0.13, 0), Vector2(0.13, 3.5)]), 3)
	forge.paint(Kit.L.SMOOTH, ZINC, Kit.M.METAL, 50, 130)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(5.25, EAVE), Vector2(3.35, 5.46), Vector2(1.3, 6.8), Vector2(0, 8.6)]) if columns else PackedVector2Array([Vector2(5.25, EAVE), Vector2(0, 8.0)]))


## Colisión: basamento ochavado, escalones de 15 cm, alfardas y los siete barandales.
static func solids(out: PackedFloat32Array) -> void:
	octo_solid(out, Vector3.ZERO, 4.74, DECK)
	for k in 5:
		var top := DECK - RISER * (k + 1)
		solid(out, Vector3(0, top * 0.5, 4.74 + TREAD * (k + 0.5)), Vector3(2.4, top, TREAD))
	for x: float in [-1.33, 1.33]:
		solid(out, Vector3(x, 0.55, 5.6), Vector3(0.3, 1.1, 1.8))
	for i in range(1, 8):
		var yaw := PI * 0.25 * i
		solid(out, Vector3(sin(yaw) * REACH, DECK + 0.5, cos(yaw) * REACH), Vector3(REACH * tan(PI * 0.125) * 2.0, 1.0, 0.12), yaw)


## Un octágono es la unión exacta de cuatro franjas de cara a cara.
static func octo_solid(out: PackedFloat32Array, foot: Vector3, apothem: float, height: float) -> void:
	for i in 4:
		solid(out, foot + Vector3(0, height * 0.5, 0), Vector3(apothem * 2.0 * tan(PI * 0.125), height, apothem * 2.0), PI * 0.25 * i)


static func solid(out: PackedFloat32Array, center: Vector3, size: Vector3, yaw := 0.0) -> void:
	out.append_array(PackedFloat32Array([center.x, center.y, center.z, size.x, size.y, size.z, yaw]))
