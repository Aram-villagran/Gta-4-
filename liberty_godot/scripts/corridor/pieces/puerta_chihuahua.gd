extends RefCounted
## Puerta de Chihuahua, del escultor Sebastián: 42 m de acero rojo. Dos brazos escalonados
## de sección triangular suben inclinados desde lados opuestos y se cruzan en lo alto sobre
## un arco facetado y abocinado. Origen en el centro de la glorieta, con el paso hacia ±Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Base := preload("res://scripts/corridor/pieces/puerta_base.gd")

const STEEL := Color(0.82, 0.19, 0.08)
const SEAM := Color(0.44, 0.10, 0.045)
const TOP := 42.0
const STEPS := 12
## Pie y cabeza del brazo derecho en planta. El izquierdo es el mismo girado media vuelta.
const FOOT := Vector2(24.5, -6.0)
const HEAD := Vector2(-5.5, 4.2)
const KEEL := 5.0
const WIDE := 3.1
const NARROW := 2.2
## Sección del arco (radio, z): garganta al centro, labios adelante y atrás, lomo afuera.
const RING: Array[Vector2] = [Vector2(7.8, 0), Vector2(11, 5.6), Vector2(14, 0), Vector2(11, -5.6), Vector2(7.8, 0)]
## De muy lejos la sección se queda en triángulo.
const RING_FAR: Array[Vector2] = [Vector2(7.8, 0), Vector2(13, 5.6), Vector2(13, -5.6), Vector2(7.8, 0)]
const SPRING := 12.0


static func build(forge: Forge, lod: int) -> void:
	forge.ambient(0.85, 1.0)
	_arch(forge, lod)
	for turn in 2:
		forge.xf = limb_frame(turn)
		_limb(forge, [STEPS, STEPS, 2][mini(lod, 2)], lod)
	forge.at(Vector3.ZERO)
	if lod == 0:
		Base.build(forge)
	elif lod == 1:
		Base.far(forge)


static func build_boxes() -> PackedFloat32Array:
	return Base.build_boxes()


## Marco del brazo: +X sube hacia la cabeza y el origen queda en la arista del primer peldaño.
static func limb_frame(turn: int) -> Transform3D:
	var side := 1.0 - 2.0 * turn
	var foot := Vector3(FOOT.x * side, Base.PAD, FOOT.y * side)
	var way := Vector3((HEAD.x - FOOT.x) * side, 0, (HEAD.y - FOOT.y) * side).normalized()
	return Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), foot)


## Acero esmaltado. La emisión nocturna finge los reflectores del piso: baja con la altura.
static func _steel(forge: Forge, height: float, tone := 1.0) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(STEEL.r * tone, STEEL.g * tone, STEEL.b * tone), Forge.Mode.LAMP, 0, int(lerpf(7.0, 1.5, clampf(height / TOP, 0.0, 1.0))))


static func _limb(forge: Forge, steps: int, lod: int) -> void:
	var run := HEAD.distance_to(FOOT)
	var rise := TOP - Base.PAD
	for i in steps:
		var a := Vector3(run * i / steps, rise * i / steps, lerpf(WIDE, NARROW, float(i) / steps))
		var b := Vector3(run * (i + 1) / steps, rise * (i + 1) / steps, lerpf(WIDE, NARROW, float(i + 1) / steps))
		var back := Vector3(1, 1, -1)
		var lip := Vector3(a.x, b.y, a.z)
		_steel(forge, a.y, 0.94)
		forge.quad(a * back, a, lip, lip * back)
		_steel(forge, a.y, 1.06)
		forge.quad(lip, b, b * back, lip * back)
		_steel(forge, a.y)
		forge.tri(a, b, lip)
		forge.tri(a * back, lip * back, b * back)
	var bands := steps if lod == 0 else 1
	for i in bands:
		_flank(forge, float(i) / bands, float(i + 1) / bands, lod == 0)
	_steel(forge, TOP)
	forge.tri(Vector3(run, rise - KEEL, 0), Vector3(run, rise, -NARROW), Vector3(run, rise, NARROW))


## Tramo de los dos paños que bajan de los peldaños a la quilla, con sus costuras de placa.
static func _flank(forge: Forge, from: float, to: float, seams: bool) -> void:
	for side: float in [1.0, -1.0]:
		var a := _edge(from, side)
		var b := _edge(to, side)
		var p := _keel(from)
		var q := _keel(to)
		_steel(forge, a.y, 0.98 if side > 0.0 else 0.9)
		if side > 0.0:
			forge.quad(a, p, q, b)
		else:
			forge.quad(p, a, b, q)
		if seams:
			forge.paint(Forge.Layer.SMOOTH, SEAM, Forge.Mode.PAINT)
			var off := (p - a).cross(b - a).normalized() * 0.02 * side
			_strip(forge, b + off, q + off, (b - a).normalized() * 0.03, side)
			_strip(forge, a.lerp(p, 0.5) + off, b.lerp(q, 0.5) + off, (a - p).normalized() * 0.03, side)


static func _strip(forge: Forge, from: Vector3, to: Vector3, half: Vector3, side: float) -> void:
	if side > 0.0:
		forge.quad(from - half, to - half, to + half, from + half)
	else:
		forge.quad(to - half, from - half, from + half, to + half)


static func _edge(t: float, side: float) -> Vector3:
	return Vector3(HEAD.distance_to(FOOT) * t, (TOP - Base.PAD) * t, lerpf(WIDE, NARROW, t) * side)


static func _keel(t: float) -> Vector3:
	return Vector3(lerpf(KEEL, HEAD.distance_to(FOOT), t), (TOP - Base.PAD - KEEL) * t, 0)


static func _arch(forge: Forge, lod: int) -> void:
	var ring := RING_FAR if lod >= 2 else RING
	for k in ring.size() - 1:
		var p := _path(ring[k])
		var q := _path(ring[k + 1])
		for i in p.size() - 1:
			var tone: float = [1.0, 1.04, 0.95, 0.9][k] * (1.0 if i % 2 == 0 else 0.96)
			_plates(forge, [p[i], p[i + 1], q[i + 1], q[i]], 3 if lod == 0 else 1, tone)


## Faceta del arco partida en placas, con la costura en la arista común de cada par.
static func _plates(forge: Forge, face: Array[Vector3], count: int, tone: float) -> void:
	var out := (face[1] - face[0]).cross(face[3] - face[0]).normalized() * 0.03
	var along := (face[1] - face[0]).normalized() * 0.03
	for k in count:
		var a := face[0].lerp(face[1], float(k) / count)
		var b := face[0].lerp(face[1], float(k + 1) / count)
		var c := face[3].lerp(face[2], float(k + 1) / count)
		var d := face[3].lerp(face[2], float(k) / count)
		_steel(forge, minf(a.y, b.y), tone)
		forge.quad(a, b, c, d)
		if k > 0:
			forge.paint(Forge.Layer.SMOOTH, SEAM, Forge.Mode.PAINT)
			forge.quad(a + out - along, a + out + along, d + out + along, d + out - along)


## Contorno anguloso del arco para un punto de la sección, de pie a pie.
static func _path(at: Vector2) -> PackedVector3Array:
	var r := at.x
	var half: Array[Vector2] = [Vector2(r * 1.12, Base.DECK), Vector2(r, SPRING), Vector2(r * 0.72, SPRING + r * 0.82)]
	var out := PackedVector3Array()
	for p in half:
		out.append(Vector3(-p.x, p.y, at.y))
	out.append(Vector3(0, SPRING + r * 1.26, at.y * 0.8))
	for i in 3:
		out.append(Vector3(half[2 - i].x, half[2 - i].y, at.y))
	return out
