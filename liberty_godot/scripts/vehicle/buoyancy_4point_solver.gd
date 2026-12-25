class_name Buoyancy4PointSolver
extends RefCounted

const WATER_DENSITY := 1025.0
const GRAVITY_MPS2 := 9.81
const LINEAR_DRAG_X := 2.4
const LINEAR_DRAG_Y := 4.8
const LINEAR_DRAG_Z := 1.15
const ANGULAR_DRAG := 2.6
const BUFFER_SIZE := 8

enum OutIdx {
	FX = 0,
	FY = 1,
	FZ = 2,
	TX = 3,
	TY = 4,
	TZ = 5,
	SUBMERGED_RATIO = 6,
	MAX_CORNER_DEPTH = 7
}

static func create_force_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(BUFFER_SIZE)
	buf.fill(0.0)
	return buf

static func _corner_sign_x(idx: int) -> float:
	return -1.0 if (idx == 0 or idx == 2) else 1.0

static func _corner_sign_z(idx: int) -> float:
	return -1.0 if (idx == 0 or idx == 1) else 1.0

static func accumulate_4point_forces(
	out_buf: PackedFloat32Array,
	xform: Transform3D,
	lin_vel: Vector3,
	ang_vel: Vector3,
	half_extents: Vector3,
	displaced_volume_m3: float,
	time_s: float,
	shore_x: float
) -> void:
	if out_buf.size() < BUFFER_SIZE:
		return
	out_buf.fill(0.0)
	var hx := maxf(0.15, HarborWaveSolver.sanitize_float(half_extents.x, 0.95))
	var hy := maxf(0.15, HarborWaveSolver.sanitize_float(half_extents.y, 0.72))
	var hz := maxf(0.15, HarborWaveSolver.sanitize_float(half_extents.z, 2.25))
	var vol := maxf(0.05, HarborWaveSolver.sanitize_float(displaced_volume_m3, 1.1))
	for i in range(4):
		_accumulate_corner(out_buf, i, xform, Vector3(hx, hy, hz), vol, time_s, shore_x)
	if out_buf[OutIdx.SUBMERGED_RATIO] <= 0.0001:
		out_buf.fill(0.0)
		return
	_apply_drag(out_buf, xform.basis, lin_vel, ang_vel, vol)

static func _accumulate_corner(out_buf: PackedFloat32Array, i: int, xform: Transform3D,
		half: Vector3, vol: float, time_s: float, shore_x: float) -> void:
	var world_pt := xform * Vector3(
		_corner_sign_x(i) * half.x * 0.85, -half.y * 0.75, _corner_sign_z(i) * half.z * 0.85)
	if not HarborWaveSolver.is_in_water_zone(world_pt, shore_x):
		return
	var surf_y := HarborWaveSolver.sample_water_height(world_pt.x, world_pt.z, time_s, shore_x)
	var depth := surf_y - world_pt.y
	if depth <= 0.0:
		return
	var sub_frac := clampf(depth / (half.y * 2.0), 0.0, 1.0)
	var f_up := WATER_DENSITY * GRAVITY_MPS2 * vol * 0.25 * sub_frac
	var torque := (world_pt - xform.origin).cross(Vector3(0.0, f_up, 0.0))
	out_buf[OutIdx.FY] += f_up
	out_buf[OutIdx.TX] += torque.x
	out_buf[OutIdx.TY] += torque.y
	out_buf[OutIdx.TZ] += torque.z
	out_buf[OutIdx.SUBMERGED_RATIO] += sub_frac * 0.25
	out_buf[OutIdx.MAX_CORNER_DEPTH] = maxf(out_buf[OutIdx.MAX_CORNER_DEPTH], depth)

static func _apply_drag(out_buf: PackedFloat32Array, basis: Basis, lin_vel: Vector3,
		ang_vel: Vector3, vol: float) -> void:
	var ratio := out_buf[OutIdx.SUBMERGED_RATIO]
	var local_vel := basis.inverse() * lin_vel
	var drag_local := Vector3(
		-local_vel.x * absf(local_vel.x) * LINEAR_DRAG_X * WATER_DENSITY * 0.015,
		-local_vel.y * LINEAR_DRAG_Y * WATER_DENSITY * 0.18,
		-local_vel.z * absf(local_vel.z) * LINEAR_DRAG_Z * WATER_DENSITY * 0.015
	)
	var drag_world := (basis * drag_local) * ratio
	var ang_damp := -ang_vel * (ANGULAR_DRAG * vol * 140.0 * ratio)
	out_buf[OutIdx.FX] += drag_world.x
	out_buf[OutIdx.FY] += drag_world.y
	out_buf[OutIdx.FZ] += drag_world.z
	out_buf[OutIdx.TX] += ang_damp.x
	out_buf[OutIdx.TY] += ang_damp.y
	out_buf[OutIdx.TZ] += ang_damp.z

static func evaluate_body_buoyancy(
	xform: Transform3D,
	lin_vel: Vector3,
	ang_vel: Vector3,
	half_extents: Vector3,
	displaced_volume_m3: float,
	time_s: float,
	shore_x: float
) -> Dictionary:
	var buf := create_force_buffer()
	accumulate_4point_forces(
		buf, xform, lin_vel, ang_vel, half_extents, displaced_volume_m3, time_s, shore_x
	)
	return {
		"force": Vector3(buf[OutIdx.FX], buf[OutIdx.FY], buf[OutIdx.FZ]),
		"torque": Vector3(buf[OutIdx.TX], buf[OutIdx.TY], buf[OutIdx.TZ]),
		"submerged_ratio": buf[OutIdx.SUBMERGED_RATIO],
		"max_corner_depth": buf[OutIdx.MAX_CORNER_DEPTH]
	}
