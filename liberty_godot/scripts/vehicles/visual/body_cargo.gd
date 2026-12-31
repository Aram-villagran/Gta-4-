extends RefCounted
## Módulos de carga: caja redondeada del camión, plataforma con pluma de la
## grúa y semirremolque del tráiler. Todo en la malla de detalles del vehículo.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const WHITE := Color(0.83, 0.83, 0.80, 0.95)
const RUBBER := Color(0.05, 0.05, 0.055, 0.9)
const AMBER := Color(1.0, 0.45, 0.04, 0.1)


static func append(sink: BodySink, profile: BezierBodyProfile, model: String, body: Vector3) -> void:
	var ground := profile.origin.y
	var cab_end := profile.origin.z + profile.half_length_m
	var tail := body.z * 0.5
	match model:
		"truck":
			_frame(sink, ground + profile.axle_height_m + 0.22, cab_end - 0.4, tail, body.x)
			_van_box(sink, Vector2(ground + 1.02, ground + 3.25), cab_end + 0.08, tail, body.x + 0.08)
			_tail_lamps(sink, ground + 0.86, tail, body.x)
		"tow":
			_frame(sink, ground + profile.axle_height_m + 0.22, cab_end - 0.4, tail, body.x)
			_tow_bed(sink, ground + 1.1, cab_end + 0.05, tail, body.x)
			_tail_lamps(sink, ground + 0.92, tail, body.x)
		"trailer":
			_trailer(sink, profile, ground, cab_end, tail, body.x)


## Largueros del bastidor, tanques laterales y defensa trasera.
static func _frame(sink: BodySink, y: float, from: float, to: float, width: float) -> void:
	var mid := (from + to) * 0.5
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(0.42 * side, y, mid), Vector3(0.12, 0.24, to - from), BodySink.DARK, 0.0)
		sink.tube(Vector3((width * 0.5 - 0.3) * side, y - 0.18, from + 0.55), Vector3(0.0, 0.0, 0.85),
			0.25, BodySink.METAL, 12)
	sink.box(Vector3(0.0, y - 0.24, to - 0.05), Vector3(width * 0.94, 0.14, 0.1), BodySink.TRIM, 0.03)


static func _van_box(sink: BodySink, height: Vector2, from: float, to: float, width: float) -> void:
	var size := Vector3(width, height.y - height.x, to - from)
	var center := Vector3(0.0, (height.x + height.y) * 0.5, (from + to) * 0.5)
	sink.module(center, size, 0.11, WHITE)
	_ribs(sink, center, size, 0.62)
	_cargo_doors(sink, center, size)


## Costillas verticales del costado y zoclo inferior.
static func _ribs(sink: BodySink, center: Vector3, size: Vector3, step: float) -> void:
	var count := int(size.z / step)
	for side: float in [-1.0, 1.0]:
		var x := center.x + (size.x * 0.5 + 0.006) * side
		for i in count:
			var z := center.z - size.z * 0.5 + (float(i) + 0.5) * size.z / float(count)
			sink.box(Vector3(x, center.y, z), Vector3(0.035, size.y - 0.3, 0.05), WHITE, 0.01)
		for y: float in [-0.5, 0.5]:
			sink.box(Vector3(x, center.y + y * (size.y - 0.2), center.z),
				Vector3(0.04, 0.09, size.z - 0.06), BodySink.METAL, 0.012)


static func _cargo_doors(sink: BodySink, center: Vector3, size: Vector3) -> void:
	var z := center.z + size.z * 0.5
	sink.box(Vector3(0.0, center.y, z), Vector3(0.025, size.y - 0.16, 0.02), BodySink.DARK, 0.0)
	for side: float in [-1.0, 1.0]:
		for x: float in [0.18, 0.62]:
			sink.tube(Vector3(size.x * 0.5 * x * side, center.y - size.y * 0.47, z + 0.03),
				Vector3(0.0, size.y * 0.94, 0.0), 0.018, BodySink.METAL, 6)
			sink.box(Vector3(size.x * 0.5 * x * side, center.y - size.y * 0.12, z + 0.05),
				Vector3(0.16, 0.05, 0.03), BodySink.METAL, 0.01)


static func _tail_lamps(sink: BodySink, y: float, z: float, width: float) -> void:
	for side: float in [-1.0, 1.0]:
		var x := width * 0.5 * side
		sink.box(Vector3(x * 0.78, y, z + 0.02), Vector3(0.56, 0.17, 0.07), BodySink.TRIM, 0.02)
		sink.box(Vector3(x * 0.88, y, z + 0.055), Vector3(0.2, 0.12, 0.03), BodySink.TAIL, 0.012)
		sink.box(Vector3(x * 0.72, y, z + 0.055), Vector3(0.12, 0.12, 0.03),
			BodySink.RIGHT if side > 0.0 else BodySink.LEFT, 0.012)
		sink.box(Vector3(x * 0.60, y, z + 0.055), Vector3(0.1, 0.12, 0.03), BodySink.REVERSE, 0.012)
	sink.box(Vector3(0.0, y, z + 0.03), Vector3(0.31, 0.15, 0.014), BodySink.PLATE, 0.0)


## Plataforma con bordas curvas, pluma inclinada, cabrestante y torreta ámbar.
static func _tow_bed(sink: BodySink, y: float, from: float, to: float, width: float) -> void:
	var length := to - from
	var mid := (from + to) * 0.5
	sink.module(Vector3(0.0, y, mid), Vector3(width, 0.2, length), 0.07, BodySink.PAINT, 2)
	for side: float in [-1.0, 1.0]:
		sink.module(Vector3((width * 0.5 - 0.17) * side, y + 0.3, from + length * 0.3),
			Vector3(0.34, 0.46, length * 0.56), 0.08, BodySink.PAINT, 2)
		sink.box(Vector3((width * 0.5 + 0.004) * side, y + 0.3, from + length * 0.3),
			Vector3(0.02, 0.3, length * 0.4), BodySink.METAL, 0.006)
		sink.tube(Vector3(0.36 * side, y + 0.1, from + 0.5), Vector3(-0.24 * side, 1.15, length * 0.62),
			0.075, BodySink.PAINT, 10, 0.055)
		sink.box(Vector3(0.55 * side, y - 0.18, to + 0.25), Vector3(0.1, 0.1, 0.7), BodySink.TRIM, 0.02)
	var tip := Vector3(0.0, y + 1.25, from + 0.5 + length * 0.62)
	sink.tube(tip - Vector3(0.2, 0.0, 0.0), Vector3(0.4, 0.0, 0.0), 0.1, BodySink.METAL, 12)
	sink.tube(tip, Vector3(0.0, -0.75, 0.06), 0.014, BodySink.METAL, 6)
	sink.box(tip + Vector3(0.0, -0.8, 0.06), Vector3(0.1, 0.16, 0.1), BodySink.TRIM, 0.03)
	sink.tube(Vector3(-0.32, y + 0.26, from + 0.75), Vector3(0.64, 0.0, 0.0), 0.16, BodySink.METAL, 12)
	sink.box(Vector3(0.0, y - 0.18, to + 0.58), Vector3(1.5, 0.12, 0.14), BodySink.TRIM, 0.03)


## Tractocamión: chimeneas, tanques, quinta rueda y caja de semirremolque.
static func _trailer(sink: BodySink, profile: BezierBodyProfile, ground: float, cab_end: float,
		tail: float, width: float) -> void:
	var radius := profile.wheel_radius_m
	var axle := ground + radius
	_frame(sink, axle + 0.3, cab_end - 1.6, cab_end + 2.6, width)
	for side: float in [-1.0, 1.0]:
		var x := (profile.half_width_m - 0.02) * side
		sink.tube(Vector3(x, ground + 1.0, cab_end + 0.12), Vector3(0.0, 2.3, 0.0), 0.085, BodySink.METAL, 10)
		sink.box(Vector3(x * 0.98, ground + 0.95, cab_end - 0.9), Vector3(0.34, 0.1, 1.3), BodySink.METAL, 0.03)
		for z: float in [cab_end + 0.72, cab_end + 1.85]:
			_dual(sink, Vector3((width * 0.5 - 0.27) * side, axle, z), radius)
			sink.box(Vector3((width * 0.5 - 0.27) * side, axle + radius + 0.06, z),
				Vector3(0.5, 0.03, 0.9), BodySink.TRIM, 0.01)
		# Primer eje del tándem: el segundo son las ruedas físicas traseras.
		_dual(sink, Vector3((width * 0.5 - 0.27) * side, axle, 5.4 - radius * 2.25), radius)
		sink.box(Vector3(0.75 * side, ground + 0.72, cab_end + 3.6), Vector3(0.12, 0.9, 0.12),
			BodySink.TRIM, 0.02)
	var box_from := cab_end + 0.42
	_van_box(sink, Vector2(ground + 1.24, ground + 4.05), box_from, tail, width + 0.06)
	sink.box(Vector3(0.0, axle + 0.36, 4.7), Vector3(1.1, 0.26, 3.2), BodySink.DARK, 0.0)
	_tail_lamps(sink, ground + 1.06, tail, width)
	sink.box(Vector3(0.0, ground + 0.6, tail - 0.1), Vector3(width * 0.92, 0.12, 0.1), BodySink.TRIM, 0.02)
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(0.7 * side, ground + 0.86, tail - 0.1), Vector3(0.1, 0.5, 0.08), BodySink.TRIM, 0.0)


## Par de ruedas de adorno, fijas: solo ruedan las cuatro físicas.
static func _dual(sink: BodySink, at: Vector3, radius: float) -> void:
	var half := 0.26
	sink.tube(at - Vector3(half, 0.0, 0.0), Vector3(half * 2.0, 0.0, 0.0), radius, RUBBER, 16)
	var side := signf(at.x)
	sink.tube(at + Vector3(half * side, 0.0, 0.0), Vector3(0.012 * side, 0.0, 0.0), radius * 0.6,
		BodySink.METAL, 14)
	sink.tube(at + Vector3(half * side, 0.0, 0.0), Vector3(0.09 * side, 0.0, 0.0), radius * 0.2,
		BodySink.METAL, 8)
