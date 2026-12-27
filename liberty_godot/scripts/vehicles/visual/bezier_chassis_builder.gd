class_name BezierChassisBuilder
extends RefCounted

const LONGITUDINAL_RINGS := 19
const CROSS_COLS := 7
const SKIRT_CLEARANCE_M := 0.24

static func _arch_cutout_lift(z_pos: float, axle_z: float, wheel_r: float) -> float:
	var arch_r := wheel_r * 1.24
	var dz := absf(z_pos - axle_z)
	if dz >= arch_r:
		return 0.0
	var ratio := dz / arch_r
	return sqrt(maxf(0.0, 1.0 - ratio * ratio)) * (wheel_r * 0.92)

static func _sample_cross_vertex(
	profile: BezierBodyProfile,
	eval_buf: PackedFloat32Array,
	col_idx: int,
	out_pos: PackedVector3Array,
	out_norm: PackedVector3Array,
	vert_idx: int
) -> void:
	var hw := profile.half_width_m
	var z_pos := eval_buf[BezierBodyProfile.EvalIdx.Z]
	var top_y := eval_buf[BezierBodyProfile.EvalIdx.Y]
	var n2d := Vector2(
		eval_buf[BezierBodyProfile.EvalIdx.NX],
		eval_buf[BezierBodyProfile.EvalIdx.NY]
	)
	var lift_f := _arch_cutout_lift(z_pos, profile.front_axle_z, profile.wheel_radius_m)
	var lift_r := _arch_cutout_lift(z_pos, profile.rear_axle_z, profile.wheel_radius_m)
	var skirt_y := SKIRT_CLEARANCE_M + maxf(lift_f, lift_r)
	var belt_y := maxf(skirt_y + 0.08, minf(profile.belt_height_m, top_y))
	# Columnas simétricas: 0-2 lado izquierdo, 3 eje central, 4-6 lado derecho.
	var side := signf(float(col_idx - 3))
	var pos := Vector3(0.0, top_y + profile.roof_crown_m, z_pos)
	var norm := Vector3(0.0, n2d.y, n2d.x)
	match absi(col_idx - 3):
		1:
			pos = Vector3(side * hw * 0.82, top_y, z_pos)
			norm = Vector3(side * 0.28, n2d.y, n2d.x)
		2:
			pos = Vector3(side * hw, belt_y, z_pos)
			norm = Vector3(side * 0.94, 0.34, n2d.x * 0.15)
		3:
			pos = Vector3(side * hw * 0.96, skirt_y, z_pos)
			norm = Vector3(side * 0.96, -0.28, 0.0)
	out_pos[vert_idx] = pos
	out_norm[vert_idx] = norm.normalized()

# Godot dibuja la cara horaria: con las esquinas a, b, c, d dadas en sentido
# antihorario visto desde fuera hay que emitirlas al revés.
static func _append_cap_quad(
	indices: PackedInt32Array,
	idx_cursor: int,
	a: int,
	b: int,
	c: int,
	d: int
) -> int:
	indices[idx_cursor] = a
	indices[idx_cursor + 1] = c
	indices[idx_cursor + 2] = b
	indices[idx_cursor + 3] = a
	indices[idx_cursor + 4] = d
	indices[idx_cursor + 5] = c
	return idx_cursor + 6

static func _fill_indices(indices: PackedInt32Array) -> void:
	var cur := 0
	for r in range(LONGITUDINAL_RINGS - 1):
		var row0 := r * CROSS_COLS
		var row1 := (r + 1) * CROSS_COLS
		for c in range(CROSS_COLS - 1):
			cur = _append_cap_quad(indices, cur, row0 + c, row1 + c, row1 + c + 1, row0 + c + 1)
	cur = _append_cap_quad(indices, cur, 0, 1, 5, 6)
	cur = _append_cap_quad(indices, cur, 1, 2, 4, 5)
	var last := (LONGITUDINAL_RINGS - 1) * CROSS_COLS
	cur = _append_cap_quad(indices, cur, last + 6, last + 5, last + 1, last)
	cur = _append_cap_quad(indices, cur, last + 5, last + 4, last + 2, last + 1)
	# Triángulo central de cada tapa, entre el abombado y las esquinas.
	for corner in [2, 4, 3, last + 4, last + 2, last + 3]:
		indices[cur] = corner
		cur += 1

static func build_chassis_mesh(profile: BezierBodyProfile) -> ArrayMesh:
	var total_verts := LONGITUDINAL_RINGS * CROSS_COLS
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(total_verts)
	norms.resize(total_verts)
	uvs.resize(total_verts)
	var eval_buf := BezierBodyProfile.create_eval_buffer()
	for r in range(LONGITUDINAL_RINGS):
		var u := float(r) / float(LONGITUDINAL_RINGS - 1)
		profile.evaluate_profile(eval_buf, u)
		for c in range(CROSS_COLS):
			var vi := r * CROSS_COLS + c
			_sample_cross_vertex(profile, eval_buf, c, verts, norms, vi)
			uvs[vi] = Vector2(float(c) / float(CROSS_COLS - 1), u)
	var quad_count := (LONGITUDINAL_RINGS - 1) * (CROSS_COLS - 1) + 4
	var indices := PackedInt32Array()
	indices.resize(quad_count * 6 + 6)
	_fill_indices(indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
