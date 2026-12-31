extends RefCounted
## Piezas sueltas de la carrocería (defensas, espejos, placas, manijas, barras
## y alerones) fundidas en una sola malla con el mismo material que la chapa.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const Cargo := preload("res://scripts/vehicles/visual/body_cargo.gd")
const Service := preload("res://scripts/vehicles/visual/service_details.gd")
const SPORTY: Array[String] = ["sports", "super_exotic", "aston_gt"]
const RAILED: Array[String] = ["suv"]


static func append(sink: BodySink, profile: BezierBodyProfile, model: String, body: Vector3) -> void:
	_bumpers(sink, profile)
	_sides(sink, profile)
	if model in Service.MODELS:
		Service.append(sink, profile, model, body)
	if model == "fire":
		return
	if model in ["truck", "tow", "trailer"]:
		Cargo.append(sink, profile, model, body)
		return
	_plate(sink, profile, 1.0)
	_exhaust(sink, profile)
	if model in SPORTY:
		_sport(sink, profile, model == "super_exotic")
	if model in RAILED:
		_rails(sink, profile)
	if profile.archetype == BezierBodyProfile.Archetype.PICKUP:
		_pickup(sink, profile)
	elif profile.archetype == BezierBodyProfile.Archetype.VAN:
		_van(sink, profile)


## Punto de la piel en z, `row` es el índice de fila de la sección.
static func skin(profile: BezierBodyProfile, z: float, row: int) -> Vector3:
	return BezierChassisBuilder.section(profile, z)[row]


## Defensas envolventes: tres tramos que siguen la esquina redondeada.
static func _bumpers(sink: BodySink, profile: BezierBodyProfile) -> void:
	for end: float in [-1.0, 1.0]:
		var z := profile.half_length_m * end
		var ring := BezierChassisBuilder.section(profile, z)
		var y := lerpf(ring[0].y, ring[2].y, 0.30)
		var tall := (ring[2].y - ring[0].y) * 0.42
		var width := ring[1].x
		var at := ring[0].z + end * 0.045
		sink.box(Vector3(0.0, y, at), Vector3(width * 1.5, tall, 0.13), BodySink.TRIM, 0.035)
		for side: float in [-1.0, 1.0]:
			_bumper_corner(sink, profile, Vector3(width * 0.74 * side, y, at + end * 0.065), tall)


## Dobla la esquina pegado a la piel y muere en el costado, antes de la rueda.
static func _bumper_corner(sink: BodySink, profile: BezierBodyProfile, inner: Vector3,
		tall: float) -> void:
	var side := signf(inner.x)
	var end := signf(inner.z)
	var path := PackedVector3Array([inner])
	for step: Vector2 in [Vector2(0.0, 0.05), Vector2(0.07, 0.0), Vector2(0.24, 0.0)]:
		var z := (profile.half_length_m - step.x) * end
		var ring := BezierChassisBuilder.section(profile, z)
		var wide := maxf(ring[0].x, maxf(ring[1].x, ring[2].x)) + (0.0 if step.y > 0.0 else 0.03)
		path.append(Vector3(wide * side, inner.y, ring[1].z + end * step.y))
	var up := Vector3(0.0, tall * 0.5, 0.0)
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var out := Vector3(absf(b.z - a.z) * side, 0.0, absf(b.x - a.x) * end).normalized()
		var back := out * -0.12
		sink.flat(a - up, b - up, b + up, a + up, out, BodySink.TRIM)
		sink.flat(a + up, b + up, b + up + back, a + up + back, Vector3.UP, BodySink.TRIM)
		sink.flat(a - up, b - up, b - up + back, a - up + back, Vector3.DOWN, BodySink.TRIM)


static func _sides(sink: BodySink, profile: BezierBodyProfile) -> void:
	var hl := profile.half_length_m
	var window: Array = profile.shape["windows"][0]
	var big := profile.height_m > 2.0
	var mirror := skin(profile, (float(window[0]) + 0.035) * hl, 4)
	for side: float in [-1.0, 1.0]:
		var at := Vector3((mirror.x + 0.12) * side, mirror.y + (0.24 if big else 0.05), mirror.z)
		var size := Vector3(0.11, 0.42, 0.13) if big else Vector3(0.19, 0.13, 0.11)
		sink.box(at, size, BodySink.TRIM if big else BodySink.PAINT, 0.035)
		sink.box(at + Vector3(0.0, 0.0, size.z * 0.5), Vector3(size.x * 0.8, size.y * 0.8, 0.012),
			BodySink.GLASS, 0.0)
		sink.box(Vector3((mirror.x + 0.02) * side, mirror.y, mirror.z), Vector3(0.12, 0.03, 0.06),
			BodySink.TRIM, 0.01)
		_handles(sink, profile, side)


## Manija delante de cada junta trasera de puerta.
static func _handles(sink: BodySink, profile: BezierBodyProfile, side: float) -> void:
	var seams: Array = profile.shape["seams"]
	for i in range(1, seams.size()):
		var z := float(seams[i]) * profile.half_length_m - 0.13
		var at := skin(profile, z, 3).lerp(skin(profile, z, 2), 0.35)
		sink.box(Vector3((at.x + 0.012) * side, at.y, z), Vector3(0.03, 0.028, 0.15),
			BodySink.METAL, 0.008)


static func _plate(sink: BodySink, profile: BezierBodyProfile, end: float) -> void:
	var ring := BezierChassisBuilder.section(profile, profile.half_length_m * end)
	var z := ring[0].z + end * 0.115
	sink.box(Vector3(0.0, lerpf(ring[0].y, ring[2].y, 0.62), z), Vector3(0.31, 0.15, 0.014),
		BodySink.PLATE, 0.0)


static func _exhaust(sink: BodySink, profile: BezierBodyProfile) -> void:
	var ring := BezierChassisBuilder.section(profile, profile.half_length_m)
	sink.tube(Vector3(ring[0].x * 0.62, ring[0].y - 0.01, ring[0].z - 0.12),
		Vector3(0.0, 0.0, 0.26), 0.036, BodySink.METAL, 8)


static func _sport(sink: BodySink, profile: BezierBodyProfile, winged: bool) -> void:
	var tail := profile.half_length_m - 0.16
	var deck := skin(profile, tail, 9).y
	var lift := 0.2 if winged else 0.09
	var span := profile.half_width_m * (1.75 if winged else 1.45)
	sink.box(Vector3(0.0, deck + lift, tail), Vector3(span, 0.035, 0.26), BodySink.TRIM, 0.014, -0.08)
	for side: float in [-1.0, 1.0]:
		sink.box(Vector3(span * 0.36 * side, deck + lift * 0.45, tail), Vector3(0.035, lift, 0.12),
			BodySink.TRIM, 0.01)
		sink.box(Vector3(profile.half_width_m * 0.3 * side, profile.origin.y + profile.sill_m,
			profile.half_length_m + 0.02), Vector3(0.03, 0.12, 0.2), BodySink.TRIM, 0.0)
	sink.box(Vector3(0.0, profile.origin.y + profile.sill_m - 0.01, -profile.half_length_m + 0.02),
		Vector3(profile.half_width_m * 1.5, 0.03, 0.22), BodySink.TRIM, 0.01)


static func _rails(sink: BodySink, profile: BezierBodyProfile) -> void:
	var hl := profile.half_length_m
	for side: float in [-1.0, 1.0]:
		var from := skin(profile, -0.02 * hl, 7)
		var to := skin(profile, 0.70 * hl, 7)
		var lift := Vector3(0.0, 0.055, 0.0)
		var a := Vector3(from.x * side, from.y, from.z)
		var b := Vector3(to.x * side, to.y, to.z)
		sink.tube(a + lift, b - a, 0.018, BodySink.METAL, 6)
		for foot: Vector3 in [a, b]:
			sink.tube(foot - lift * 0.3, lift * 1.4, 0.02, BodySink.TRIM, 6)


## Pickup: barra antivuelco, manija de la tapa y estribos.
static func _pickup(sink: BodySink, profile: BezierBodyProfile) -> void:
	var hl := profile.half_length_m
	var bar := skin(profile, 0.26 * hl, 6)
	var tall := 0.42
	for side: float in [-1.0, 1.0]:
		sink.tube(Vector3(bar.x * 0.96 * side, bar.y - 0.02, bar.z), Vector3(-0.06 * side, tall, 0.0),
			0.032, BodySink.TRIM, 8)
		sink.tube(Vector3((bar.x * 0.96 - 0.06) * side, bar.y + tall - 0.03, bar.z),
			Vector3(0.0, -tall + 0.04, 0.62), 0.026, BodySink.TRIM, 8)
		sink.box(Vector3((profile.half_width_m - 0.02) * side, profile.origin.y + profile.sill_m - 0.03,
			-0.02 * hl), Vector3(0.16, 0.05, hl * 0.62), BodySink.TRIM, 0.02)
	sink.tube(Vector3(-bar.x * 0.96 + 0.06, bar.y + tall - 0.02, bar.z),
		Vector3((bar.x * 0.96 - 0.06) * 2.0, 0.0, 0.0), 0.032, BodySink.TRIM, 8)
	var gate := skin(profile, hl, 3)
	sink.box(Vector3(0.0, gate.y - 0.07, hl + 0.05), Vector3(0.2, 0.05, 0.02), BodySink.TRIM, 0.008)


## Furgón: riel de la puerta corrediza, bisagras y junta de las puertas traseras.
static func _van(sink: BodySink, profile: BezierBodyProfile) -> void:
	var hl := profile.half_length_m
	for side: float in [-1.0, 1.0]:
		var rail := skin(profile, 0.55 * hl, 3)
		sink.box(Vector3((rail.x + 0.004) * side, rail.y + 0.02, 0.55 * hl),
			Vector3(0.02, 0.03, hl * 0.6), BodySink.DARK, 0.0)
		for level: float in [0.3, 0.75]:
			var tail := skin(profile, hl, 3)
			var top := skin(profile, hl, 6)
			sink.box(Vector3(tail.x * 0.93 * side, lerpf(tail.y, top.y, level), hl + 0.02),
				Vector3(0.05, 0.09, 0.04), BodySink.TRIM, 0.01)
