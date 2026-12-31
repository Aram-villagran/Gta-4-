extends RefCounted
## Vestido de los vehículos de servicio: torretas, tumbaburros, franjas y rótulos,
## fundidos en la malla de piezas. El destello lo ponen las luces de cada script.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const WHITE := Color(0.86, 0.86, 0.84, 0.95)
const RED := Color(0.62, 0.03, 0.03, 0.95)
const BLUE := Color(0.03, 0.12, 0.45, 0.95)
const GOLD := Color(0.85, 0.62, 0.12, 0.95)
const INK := Color(0.03, 0.04, 0.07, 0.95)
const OLIVE := Color(0.12, 0.13, 0.12, 0.9)
const MODELS: Array[String] = ["patrol", "patrol_tx", "armored", "fire", "ambulance"]
## Letras de 3 x 5: cada número es una fila, de arriba abajo.
const GLYPHS := {
	"P": [7, 5, 7, 4, 4], "O": [7, 5, 5, 5, 7], "L": [4, 4, 4, 4, 7], "I": [7, 2, 2, 2, 7],
	"C": [7, 4, 4, 4, 7], "E": [7, 4, 6, 4, 7], "A": [2, 5, 7, 5, 5], "M": [5, 7, 7, 5, 5],
	"B": [6, 5, 6, 5, 6], "R": [6, 5, 6, 5, 5], "S": [7, 4, 7, 1, 7], "U": [5, 5, 5, 5, 7],
	"N": [6, 5, 5, 5, 5],
}


static func append(sink: BodySink, profile: BezierBodyProfile, model: String, body: Vector3) -> void:
	match model:
		"patrol":
			_patrol(sink, profile, "POLICIA", false)
		"patrol_tx":
			_patrol(sink, profile, "POLICE", true)
		"armored":
			_armored(sink, profile)
		"fire":
			_fire(sink, profile, body)
		"ambulance":
			_ambulance(sink, profile)


## México: base azul con franja blanca y dorada. Texas: puertas blancas.
static func _patrol(sink: BodySink, profile: BezierBodyProfile, text: String, texan: bool) -> void:
	var from := profile.front_axle_z + profile.wheel_radius_m + 0.16
	var to := profile.rear_axle_z - profile.wheel_radius_m - 0.12
	if texan:
		_band(sink, profile, Vector2(from, to), Vector2(0.05, 2.95), WHITE)
	else:
		_band(sink, profile, Vector2(from - 0.02, to + 0.02), Vector2(0.95, 2.0), WHITE)
		_band(sink, profile, Vector2(from - 0.02, to + 0.02), Vector2(2.02, 2.25), GOLD)
	var at := _row(profile, (from + to) * 0.5, 1.47)
	_text(sink, text, at, 0.045 if texan else 0.036, INK if texan else BLUE)
	_light_bar(sink, profile, 0.06 * profile.half_length_m, 1.12)
	_push_bar(sink, profile)


static func _light_bar(sink: BodySink, profile: BezierBodyProfile, z: float, width: float) -> void:
	var y := _section(profile, z - profile.origin.z)[9].y
	sink.box(Vector3(0.0, y + 0.03, z), Vector3(width * 0.8, 0.05, 0.16), BodySink.TRIM, 0.01)
	sink.box(Vector3(0.0, y + 0.085, z), Vector3(width, 0.05, 0.27), BodySink.TRIM, 0.015)
	sink.box(Vector3(0.0, y + 0.135, z), Vector3(width * 0.16, 0.075, 0.24), BodySink.GLASS, 0.02)
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(width * 0.29 * side, y + 0.14, z), Vector3(width * 0.4, 0.085, 0.25),
			BodySink.BEACON_RED if side < 0.0 else BodySink.BEACON_BLUE, 0.03)


static func _push_bar(sink: BodySink, profile: BezierBodyProfile) -> void:
	var nose := _section(profile, -profile.half_length_m)
	var low := nose[0].y + 0.04
	var top := nose[3].y - 0.02
	var z := nose[0].z - 0.17
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(0.3 * side, (low + top) * 0.5, z), Vector3(0.07, top - low, 0.06),
			BodySink.TRIM, 0.015)
		sink.box(Vector3(0.3 * side, low + 0.1, z + 0.08), Vector3(0.05, 0.08, 0.16), BodySink.TRIM, 0.0)
	for level: float in [0.35, 0.95]:
		sink.tube(Vector3(-0.42, lerpf(low, top, level), z), Vector3(0.84, 0.0, 0.0), 0.028,
			BodySink.TRIM, 8)


static func _armored(sink: BodySink, profile: BezierBodyProfile) -> void:
	var nose := _section(profile, -profile.half_length_m)
	var ram := Vector3(0.0, nose[0].y + 0.28, nose[0].z - 0.24)
	sink.box(ram, Vector3(2.2, 0.62, 0.12), OLIVE, 0.04, 0.22)
	for x: float in [-0.7, 0.0, 0.7]:
		sink.box(ram + Vector3(x, 0.0, 0.14), Vector3(0.12, 0.3, 0.24), BodySink.DARK, 0.0)
	var roof := _section(profile, 0.15 * profile.half_length_m)[9]
	sink.tube(roof - Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.18, 0.0), 0.72, OLIVE, 20)
	sink.box(roof + Vector3(0.0, 0.3, 0.05), Vector3(0.82, 0.38, 0.95), OLIVE, 0.12)
	sink.tube(roof + Vector3(0.0, 0.3, -0.4), Vector3(0.0, 0.03, -0.75), 0.05, BodySink.DARK, 10)
	_light_bar(sink, profile, -0.28 * profile.half_length_m, 1.5)
	var door := _row(profile, 0.12 * profile.half_length_m, 2.35)
	_text(sink, "POLICIA", door, 0.075, WHITE)
	_steps(sink, profile)


static func _steps(sink: BodySink, profile: BezierBodyProfile) -> void:
	var span := profile.rear_axle_z - profile.front_axle_z - profile.wheel_radius_m * 2.0 - 0.5
	for side: float in [-1.0, 1.0]:
		var at := _row(profile, 0.0, 0.0)
		sink.box(Vector3(at.x * side, at.y - 0.02, at.z), Vector3(0.26, 0.06, span), BodySink.TRIM, 0.02)


## Módulo trasero con cortinas metálicas, escalera en el techo y franja blanca.
static func _fire(sink: BodySink, profile: BezierBodyProfile, body: Vector3) -> void:
	var ground := profile.origin.y
	var from := profile.origin.z + profile.half_length_m + 0.05
	var to := body.z * 0.5
	var size := Vector3(body.x, body.y - 0.78, to - from)
	var center := Vector3(0.0, ground + 0.78 + size.y * 0.5, (from + to) * 0.5)
	sink.module(center, size, 0.08, BodySink.PAINT)
	sink.box(Vector3(0.0, ground + 0.62, center.z), Vector3(1.5, 0.34, size.z - 0.2), BodySink.DARK, 0.0)
	for side: float in [-1.0, 1.0]:
		_shutters(sink, center, size, side)
		sink.box(Vector3((size.x * 0.5 + 0.004) * side, ground + 1.22, center.z),
			Vector3(0.012, 0.17, size.z - 0.06), WHITE, 0.0)
	_text(sink, "BOMBEROS", Vector3(size.x * 0.5 + 0.002, ground + 2.62, center.z), 0.042, WHITE)
	_ladder(sink, ground + body.y + 0.1, from + 0.2, to - 0.1)
	_fire_rear(sink, ground, to, size)
	_light_bar(sink, profile, profile.origin.z - 0.1, 1.7)
	_band(sink, profile, Vector2(-body.z * 0.5 + 0.45, from - 0.2), Vector2(1.85, 2.0), WHITE)


static func _shutters(sink: BodySink, center: Vector3, size: Vector3, side: float) -> void:
	var x := (size.x * 0.5 + 0.004) * side
	for i in 3:
		var z := center.z + (float(i) - 1.0) * size.z * 0.32
		sink.box(Vector3(x, center.y + 0.13, z), Vector3(0.03, 0.98, size.z * 0.285), BodySink.TRIM, 0.0)
		for slat in 7:
			sink.box(Vector3(x + 0.012 * side, center.y - 0.28 + 0.137 * float(slat), z),
				Vector3(0.03, 0.12, size.z * 0.265), BodySink.METAL, 0.008)


static func _ladder(sink: BodySink, y: float, from: float, to: float) -> void:
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(0.28 * side - 0.55, y, (from + to) * 0.5), Vector3(0.05, 0.1, to - from),
			BodySink.METAL, 0.01)
	var count := int((to - from) / 0.36)
	for i in count:
		sink.box(Vector3(-0.55, y, from + 0.18 + 0.36 * float(i)), Vector3(0.56, 0.035, 0.035),
			BodySink.METAL, 0.0)
	for z: float in [from + 0.3, to - 0.3]:
		sink.box(Vector3(-0.55, y - 0.08, z), Vector3(0.8, 0.08, 0.08), BodySink.TRIM, 0.0)
	sink.tube(Vector3(0.5, y - 0.1, from + 0.7), Vector3(0.0, 0.22, 0.0), 0.12, BodySink.METAL, 12)


## Defensa a cuadros rojos y blancos, estribo y calaveras.
static func _fire_rear(sink: BodySink, ground: float, z: float, size: Vector3) -> void:
	sink.box(Vector3(0.0, ground + 0.62, z + 0.1), Vector3(size.x * 0.96, 0.08, 0.34), BodySink.METAL, 0.02)
	sink.box(Vector3(0.0, ground + 1.75, z + 0.01), Vector3(1.1, 1.5, 0.03), BodySink.METAL, 0.02)
	for side: float in [-1.0, 1.0]:
		var x := size.x * 0.4 * side
		sink.box(Vector3(x, ground + 1.05, z + 0.02), Vector3(0.24, 0.2, 0.05), BodySink.TAIL, 0.02)
		sink.box(Vector3(x, ground + 1.3, z + 0.02), Vector3(0.24, 0.16, 0.05),
			BodySink.RIGHT if side > 0.0 else BodySink.LEFT, 0.02)
		for i in 5:
			sink.box(Vector3(x, ground + 1.52 + 0.2 * float(i), z + 0.01), Vector3(0.3, 0.18, 0.02),
				WHITE if i % 2 == 0 else GOLD, 0.0)
		sink.tube(Vector3(0.62 * side, ground + 0.95, z + 0.09), Vector3(0.0, 1.5, 0.0), 0.02,
			BodySink.METAL, 6)


static func _ambulance(sink: BodySink, profile: BezierBodyProfile) -> void:
	var hl := profile.half_length_m
	_band(sink, profile, Vector2(-0.86 * hl, 0.96 * hl), Vector2(2.2, 2.95), RED)
	var high := _section(profile, 0.45 * hl)
	var at := high[4].lerp(high[5], 0.45)
	_text(sink, "AMBULANCIA", at, 0.05, RED)
	var cross := _row(profile, -0.36 * hl, 1.45)
	for side: float in [-1.0, 1.0]:
		for arm: Vector3 in [Vector3(0.012, 0.34, 0.11), Vector3(0.012, 0.11, 0.34)]:
			sink.box(Vector3((cross.x + 0.004) * side, cross.y, cross.z), arm, BLUE, 0.0)
	_light_bar(sink, profile, -0.42 * hl, 1.5)
	var top := _section(profile, 0.93 * hl)[7]
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(top.x * 0.85 * side, top.y + 0.05, top.z), Vector3(0.24, 0.1, 0.16),
			BodySink.BEACON_RED if side < 0.0 else BodySink.BEACON_BLUE, 0.03)


static func _section(profile: BezierBodyProfile, z: float) -> PackedVector3Array:
	return BezierChassisBuilder.section(profile, z)


## Punto del costado derecho, `row` puede caer entre dos filas de la sección.
static func _row(profile: BezierBodyProfile, z: float, row: float) -> Vector3:
	var ring := _section(profile, z)
	var i := mini(int(row), ring.size() - 2)
	return ring[i].lerp(ring[i + 1], row - float(i))


## Franja que sigue la chapa de los dos costados, `rows` es (abajo, arriba).
static func _band(sink: BodySink, profile: BezierBodyProfile, span: Vector2, rows: Vector2,
		color: Color) -> void:
	var levels: Array[float] = [rows.x]
	for i in range(int(rows.x) + 1, ceili(rows.y)):
		levels.append(float(i))
	levels.append(rows.y)
	var steps := maxi(ceili((span.y - span.x) / 0.22), 1)
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side, 0.0, 0.0)
		for i in steps:
			var za := lerpf(span.x, span.y, float(i) / steps) - profile.origin.z
			var zb := lerpf(span.x, span.y, float(i + 1) / steps) - profile.origin.z
			for k in levels.size() - 1:
				sink.flat(_lift(_row(profile, za, levels[k]), side), _lift(_row(profile, zb, levels[k]), side),
					_lift(_row(profile, zb, levels[k + 1]), side),
					_lift(_row(profile, za, levels[k + 1]), side), out, color)


static func _lift(point: Vector3, side: float) -> Vector3:
	return Vector3((point.x + 0.005) * side, point.y, point.z)


## Rótulo plano centrado en `at` (costado derecho), repetido en el izquierdo.
static func _text(sink: BodySink, text: String, at: Vector3, cell: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var ahead := Vector3(0.0, 0.0, -cell * side)
		var start := Vector3((at.x + 0.014) * side, at.y + cell * 2.5, at.z) \
			- ahead * (float(text.length()) * 4.0 - 1.0) * 0.5
		for i in text.length():
			var rows: Array = GLYPHS[text[i]]
			for y in 5:
				for x in 3:
					if int(rows[y]) & (4 >> x) == 0:
						continue
					var corner := start + ahead * float(i * 4 + x) - Vector3(0.0, cell * float(y), 0.0)
					var down := Vector3(0.0, -cell, 0.0)
					sink.flat(corner, corner + ahead, corner + ahead + down, corner + down,
						Vector3(side, 0.0, 0.0), color)
