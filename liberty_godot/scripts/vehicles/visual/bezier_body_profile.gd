class_name BezierBodyProfile
extends RefCounted

enum Archetype {
	SEDAN = 0,
	COMPACT = 1,
	COUPE = 2,
	PICKUP = 3,
	PATROL = 4
}

enum EvalIdx {
	Z = 0,
	Y = 1,
	DZ = 2,
	DY = 3,
	NX = 4,
	NY = 5
}

const EVAL_BUFFER_SIZE := 6
const ARCHETYPE_COUNT := 5

var archetype: int = Archetype.SEDAN
var half_width_m: float = 0.92
var half_length_m: float = 2.25
var belt_height_m: float = 0.78
var roof_crown_m: float = 0.055
var wheel_radius_m: float = 0.34
var front_axle_z: float = -1.36
var rear_axle_z: float = 1.36
var _ctrl_points: PackedVector2Array = PackedVector2Array()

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
	_ctrl_points.resize(12)
	match archetype:
		Archetype.COMPACT:
			_set_dimensions(0.88, 1.92, 0.76, 0.05, 0.31, -1.18, 1.18)
			_set_segments(
				Vector2(-1.92, 0.56), Vector2(-1.82, 0.76), Vector2(-1.32, 0.80), Vector2(-0.96, 0.82),
				Vector2(-0.96, 0.82), Vector2(-0.62, 1.38), Vector2(0.55, 1.40), Vector2(1.42, 1.34),
				Vector2(1.42, 1.34), Vector2(1.74, 1.24), Vector2(1.88, 0.92), Vector2(1.92, 0.64)
			)
		Archetype.COUPE:
			_set_dimensions(0.95, 2.22, 0.72, 0.045, 0.34, -1.34, 1.32)
			_set_segments(
				Vector2(-2.22, 0.48), Vector2(-2.08, 0.70), Vector2(-1.42, 0.74), Vector2(-0.88, 0.76),
				Vector2(-0.88, 0.76), Vector2(-0.46, 1.24), Vector2(0.32, 1.25), Vector2(0.86, 1.16),
				Vector2(0.86, 1.16), Vector2(1.36, 0.92), Vector2(1.96, 0.84), Vector2(2.22, 0.68)
			)
		Archetype.PICKUP:
			_set_dimensions(1.02, 2.48, 0.92, 0.04, 0.39, -1.52, 1.48)
			_set_segments(
				Vector2(-2.48, 0.72), Vector2(-2.36, 0.96), Vector2(-1.72, 0.98), Vector2(-1.18, 1.00),
				Vector2(-1.18, 1.00), Vector2(-0.84, 1.66), Vector2(0.08, 1.68), Vector2(0.34, 1.64),
				Vector2(0.34, 1.64), Vector2(0.42, 1.02), Vector2(1.65, 1.00), Vector2(2.48, 0.98)
			)
		_:
			_set_dimensions(0.92, 2.26, 0.78, 0.055, 0.34, -1.36, 1.36)
			_set_segments(
				Vector2(-2.26, 0.54), Vector2(-2.12, 0.76), Vector2(-1.46, 0.80), Vector2(-0.98, 0.82),
				Vector2(-0.98, 0.82), Vector2(-0.56, 1.36), Vector2(0.46, 1.38), Vector2(0.96, 1.30),
				Vector2(0.96, 1.30), Vector2(1.38, 0.90), Vector2(1.98, 0.86), Vector2(2.26, 0.72)
			)

func _set_dimensions(
	hw: float,
	hl: float,
	belt: float,
	crown: float,
	wr: float,
	fz: float,
	rz: float
) -> void:
	half_width_m = hw
	half_length_m = hl
	belt_height_m = belt
	roof_crown_m = crown
	wheel_radius_m = wr
	front_axle_z = fz
	rear_axle_z = rz

func _set_segments(
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	p4: Vector2, p5: Vector2, p6: Vector2, p7: Vector2,
	p8: Vector2, p9: Vector2, p10: Vector2, p11: Vector2
) -> void:
	_ctrl_points[0] = p0
	_ctrl_points[1] = p1
	_ctrl_points[2] = p2
	_ctrl_points[3] = p3
	_ctrl_points[4] = p4
	_ctrl_points[5] = p5
	_ctrl_points[6] = p6
	_ctrl_points[7] = p7
	_ctrl_points[8] = p8
	_ctrl_points[9] = p9
	_ctrl_points[10] = p10
	_ctrl_points[11] = p11

func evaluate_profile(out_buf: PackedFloat32Array, u_norm: float) -> void:
	if out_buf.size() < EVAL_BUFFER_SIZE:
		return
	if _ctrl_points.size() < 12:
		configure(archetype)
	var u := clampf(sanitize_float(u_norm, 0.0), 0.0, 1.0)
	var scaled := u * 3.0
	var seg := mini(int(floor(scaled)), 2)
	var t := clampf(scaled - float(seg), 0.0, 1.0)
	var base := seg * 4
	var p0 := _ctrl_points[base]
	var p1 := _ctrl_points[base + 1]
	var p2 := _ctrl_points[base + 2]
	var p3 := _ctrl_points[base + 3]
	var omt := 1.0 - t
	var pos := p0 * (omt * omt * omt) + p1 * (3.0 * omt * omt * t) + p2 * (3.0 * omt * t * t) + p3 * (t * t * t)
	var d1 := (p1 - p0) * (3.0 * omt * omt)
	var d2 := (p2 - p1) * (6.0 * omt * t)
	var d3 := (p3 - p2) * (3.0 * t * t)
	_write_eval(out_buf, pos, d1 + d2 + d3)

static func _write_eval(out_buf: PackedFloat32Array, pos: Vector2, deriv: Vector2) -> void:
	var n_raw := Vector2(-deriv.y, deriv.x)
	var n_unit := n_raw.normalized() if n_raw.length_squared() > 0.000001 else Vector2(0.0, 1.0)
	out_buf[EvalIdx.Z] = pos.x
	out_buf[EvalIdx.Y] = pos.y
	out_buf[EvalIdx.DZ] = deriv.x
	out_buf[EvalIdx.DY] = deriv.y
	out_buf[EvalIdx.NX] = n_unit.x
	out_buf[EvalIdx.NY] = n_unit.y
