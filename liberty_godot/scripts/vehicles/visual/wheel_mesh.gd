extends RefCounted
## Rueda torneada: neumático con hombros y huella, y rin de radios con disco.
## Dos mallas por radio compartidas por todos los coches, así el motor junta las
## repetidas en una sola llamada. Eje de giro Y (el nodo la acuesta).

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const RUBBER := Color(0.032, 0.032, 0.036, 0.9)
const DISC := Color(0.36, 0.37, 0.39, 0.9)
const CALIPER := Color(0.6, 0.07, 0.05, 0.9)
const ALLOY := Color(0.62, 0.64, 0.67, 0.9)
const HOLLOW := Color(0.05, 0.05, 0.055, 0.9)
const SEGMENTS := 28
const SPOKES := 5
## Medio ancho del neumático en radios.
const HALF := 0.33

static var _cache: Dictionary = {}
static var _rubber: StandardMaterial3D = null
static var _alloy: StandardMaterial3D = null


## `caliper` solo donde el neumático no gira con la rueda visual.
static func tire(radius: float, caliper := true) -> ArrayMesh:
	var key := "t%.3f%s" % [radius, caliper]
	if not _cache.has(key):
		var sink := BodySink.new()
		_lathe(sink, PackedVector2Array([Vector2(0.62, -0.72), Vector2(0.70, -1.0), Vector2(0.88, -1.0),
			Vector2(0.97, -0.88), Vector2(1.0, -0.6), Vector2(1.0, 0.6), Vector2(0.97, 0.88),
			Vector2(0.88, 1.0), Vector2(0.70, 1.0), Vector2(0.62, 0.72)]), radius, RUBBER)
		if caliper:
			sink.box(Vector3(0.0, 0.0, -radius * 0.42), Vector3(radius * 0.36, radius * 0.4, radius * 0.16),
				CALIPER, radius * 0.03)
		_cache[key] = sink.commit(_material(false))
	return _cache[key]


## Rin con labio, plato, radios dobles, maza y disco de freno.
static func rim(radius: float) -> ArrayMesh:
	var key := "r%.3f" % radius
	if not _cache.has(key):
		var sink := BodySink.new()
		_lathe(sink, PackedVector2Array([Vector2(0.65, 0.80), Vector2(0.60, 0.86), Vector2(0.56, 0.70),
			Vector2(0.55, 0.0), Vector2(0.56, -0.70), Vector2(0.60, -0.86), Vector2(0.65, -0.80)]),
			radius, ALLOY)
		for side: float in [-1.0, 1.0]:
			var face := radius * HALF * side
			sink.tube(Vector3(0.0, face * 0.2, 0.0), Vector3(0.0, face * 0.06, 0.0), radius * 0.46, DISC, 18)
			sink.tube(Vector3(0.0, face * 0.1, 0.0), Vector3(0.0, face * 0.05, 0.0), radius * 0.555, HOLLOW, 18)
			sink.tube(Vector3(0.0, face * 0.2, 0.0), Vector3(0.0, face * 0.56, 0.0), radius * 0.17, ALLOY, 10,
				radius * 0.11)
			for i in SPOKES:
				_spoke(sink, radius, face, TAU * float(i) / float(SPOKES))
		_cache[key] = sink.commit(_material(true))
	return _cache[key]


static func _spoke(sink: BodySink, radius: float, face: float, angle: float) -> void:
	var out := Vector3(cos(angle), 0.0, sin(angle))
	var wide := Vector3(-out.z, 0.0, out.x)
	var up := Vector3(0.0, signf(face), 0.0)
	for twin: float in [-1.0, 1.0]:
		var a := out * radius * 0.12 + wide * radius * 0.045 * twin + Vector3(0.0, face * 0.72, 0.0)
		var b := out * radius * 0.57 + wide * radius * 0.13 * twin + Vector3(0.0, face * 0.80, 0.0)
		var w := wide * radius * 0.036
		var deep := Vector3(0.0, -face * 0.25, 0.0)
		sink.flat(a - w, a + w, b + w, b - w, up, ALLOY)
		sink.flat(a - w, b - w, b - w + deep, a - w + deep, -wide, ALLOY)
		sink.flat(a + w, b + w, b + w + deep, a + w + deep, wide, ALLOY)


## Perfil (radio, semiancho) relativo girado alrededor de Y; el contorno recorre
## el sólido dejando el exterior a la izquierda de la marcha.
static func _lathe(sink: BodySink, outline: PackedVector2Array, radius: float, color: Color) -> void:
	for i in outline.size() - 1:
		var a := outline[i] * Vector2(radius, radius * HALF)
		var b := outline[i + 1] * Vector2(radius, radius * HALF)
		var slope := Vector2(b.y - a.y, a.x - b.x).normalized()
		for s in SEGMENTS:
			var u := Vector2.from_angle(TAU * float(s) / float(SEGMENTS))
			var v := Vector2.from_angle(TAU * float(s + 1) / float(SEGMENTS))
			var nu := Vector3(u.x * slope.x, slope.y, u.y * slope.x)
			var nv := Vector3(v.x * slope.x, slope.y, v.y * slope.x)
			sink.quad(PackedVector3Array([Vector3(u.x * a.x, a.y, u.y * a.x),
				Vector3(v.x * a.x, a.y, v.y * a.x), Vector3(v.x * b.x, b.y, v.y * b.x),
				Vector3(u.x * b.x, b.y, u.y * b.x)]), PackedVector3Array([nu, nv, nv, nu]), color)


static func _material(metal: bool) -> StandardMaterial3D:
	if _alloy == null:
		_alloy = StandardMaterial3D.new()
		_alloy.metallic = 0.7
		_alloy.roughness = 0.34
		_rubber = StandardMaterial3D.new()
		_rubber.roughness = 0.94
		for material: StandardMaterial3D in [_alloy, _rubber]:
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
	return _alloy if metal else _rubber
