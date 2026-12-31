class_name BezierBodyProfile
extends RefCounted

enum Archetype {
	SEDAN = 0,
	COMPACT = 1,
	COUPE = 2,
	PICKUP = 3,
	PATROL = 4,
	SUV = 5,
	VAN = 6,
	TRUCK = 7,
	TRACTOR = 8,
	ARMORED = 9
}

enum EvalIdx {
	Z = 0,
	Y = 1,
	DZ = 2,
	DY = 3,
	NX = 4,
	NY = 5
}

const BodyShapes := preload("res://scripts/vehicles/visual/body_shapes.gd")
const EVAL_BUFFER_SIZE := 6
const ARCHETYPE_COUNT := 10
## Muestras por tramo con las que se busca la altura en un z cualquiera.
const LINE_STEPS := 10

var archetype: int = Archetype.SEDAN
var half_width_m: float = 0.92
var half_length_m: float = 2.25
var height_m: float = 1.45
var belt_height_m: float = 0.78
var sill_m: float = 0.2
var roof_crown_m: float = 0.04
var wheel_radius_m: float = 0.34
var front_axle_z: float = -1.36
var rear_axle_z: float = 1.36
## Altura del centro de la rueda asentada: el paso de rueda se corta ahí.
var axle_height_m: float = 0.34
## Desplazamiento del suelo del perfil al origen del vehículo.
var origin := Vector3.ZERO
var shape: Dictionary = {}
var _ctrl_points: PackedVector2Array = PackedVector2Array()
var _line: PackedVector2Array = PackedVector2Array()

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func create_eval_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(EVAL_BUFFER_SIZE)
	buf.fill(0.0)
	return buf

func configure(arch_id: int) -> void:
	archetype = clampi(arch_id, 0, ARCHETYPE_COUNT - 1)
	shape = BodyShapes.get_shape(archetype)
	var dims: Array = shape["dims"]
	belt_height_m = dims[3]
	sill_m = dims[4]
	wheel_radius_m = dims[5]
	axle_height_m = dims[5]
	front_axle_z = dims[6]
	rear_axle_z = dims[7]
	_shape_line(dims[0], dims[1], dims[2])

## Ajusta la silueta a las medidas y ejes reales de un modelo, sin deformar los
## pasos de rueda como haría escalar la malla terminada.
func fit(size: Vector3, radius: float, front_z: float, rear_z: float) -> void:
	var ratio := size.y / height_m
	belt_height_m *= ratio
	sill_m *= ratio
	wheel_radius_m = radius
	axle_height_m = radius
	front_axle_z = front_z
	rear_axle_z = rear_z
	_shape_line(size.x * 0.5, size.z * 0.5, size.y)

func _shape_line(half_width: float, half_length: float, height: float) -> void:
	half_width_m = half_width
	half_length_m = half_length
	height_m = height
	var line: Array = shape["line"]
	_ctrl_points.resize(line.size() / 2)
	for i in _ctrl_points.size():
		_ctrl_points[i] = Vector2(float(line[i * 2]) * half_length, float(line[i * 2 + 1]) * height)
	_line.resize(segment_count() * LINE_STEPS + 1)
	for i in _line.size():
		_line[i] = _point(float(i) / float(_line.size() - 1))

func segment_count() -> int:
	return (_ctrl_points.size() - 1) / 3

## Punto de unión entre tramos: 0 es el morro y segment_count() la cola.
func joint_z(index: int) -> float:
	return _ctrl_points[index * 3].x

## Altura de la silueta en un z del vehículo (la línea es monótona en z).
func height_at(z: float) -> float:
	var last := _line.size() - 1
	if z <= _line[0].x:
		return _line[0].y
	for i in last:
		if z <= _line[i + 1].x:
			var span := maxf(_line[i + 1].x - _line[i].x, 0.00001)
			return lerpf(_line[i].y, _line[i + 1].y, (z - _line[i].x) / span)
	return _line[last].y

func line_points() -> PackedVector2Array:
	return _line

func _point(u: float) -> Vector2:
	var scaled := u * float(segment_count())
	var seg := mini(int(floor(scaled)), segment_count() - 1)
	var b := seg * 3
	return _ctrl_points[b].bezier_interpolate(_ctrl_points[b + 1], _ctrl_points[b + 2],
		_ctrl_points[b + 3], scaled - float(seg))

func evaluate_profile(out_buf: PackedFloat32Array, u_norm: float) -> void:
	if out_buf.size() < EVAL_BUFFER_SIZE:
		return
	if _ctrl_points.is_empty():
		configure(archetype)
	var u := clampf(sanitize_float(u_norm, 0.0), 0.0, 1.0)
	var scaled := u * float(segment_count())
	var seg := mini(int(floor(scaled)), segment_count() - 1)
	var b := seg * 3
	var t := scaled - float(seg)
	var deriv := _ctrl_points[b].bezier_derivative(_ctrl_points[b + 1], _ctrl_points[b + 2],
		_ctrl_points[b + 3], t)
	_write_eval(out_buf, _point(u), deriv)

static func _write_eval(out_buf: PackedFloat32Array, pos: Vector2, deriv: Vector2) -> void:
	var n_raw := Vector2(-deriv.y, deriv.x)
	var n_unit := n_raw.normalized() if n_raw.length_squared() > 0.000001 else Vector2(0.0, 1.0)
	out_buf[EvalIdx.Z] = pos.x
	out_buf[EvalIdx.Y] = pos.y
	out_buf[EvalIdx.DZ] = deriv.x
	out_buf[EvalIdx.DY] = deriv.y
	out_buf[EvalIdx.NX] = n_unit.x
	out_buf[EvalIdx.NY] = n_unit.y
