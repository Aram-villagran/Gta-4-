class_name H7BezierBodyChecks
extends RefCounted

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_bezier_analytical_normals_vs_finite_diff(failures)
	_check_all_archetypes_valid_chassis_meshes(failures)
	_check_prewarmer_cache_and_instance_isolation(failures)
	_check_nan_inf_sanitization(failures)
	_check_faces_look_outwards(failures)
	return failures

static func _check_bezier_analytical_normals_vs_finite_diff(failures: Array[String]) -> void:
	var prof := BezierBodyProfile.new()
	prof.configure(BezierBodyProfile.Archetype.COUPE)
	var buf_c := BezierBodyProfile.create_eval_buffer()
	var buf_p := BezierBodyProfile.create_eval_buffer()
	var buf_m := BezierBodyProfile.create_eval_buffer()
	var eps := 0.0005
	for sample_u in [0.12, 0.48, 0.84]:
		prof.evaluate_profile(buf_c, sample_u)
		prof.evaluate_profile(buf_p, sample_u + eps)
		prof.evaluate_profile(buf_m, sample_u - eps)
		var fd_tan := Vector2(
			buf_p[BezierBodyProfile.EvalIdx.Z] - buf_m[BezierBodyProfile.EvalIdx.Z],
			buf_p[BezierBodyProfile.EvalIdx.Y] - buf_m[BezierBodyProfile.EvalIdx.Y]
		).normalized()
		var fd_norm := Vector2(-fd_tan.y, fd_tan.x)
		var an_norm := Vector2(
			buf_c[BezierBodyProfile.EvalIdx.NX],
			buf_c[BezierBodyProfile.EvalIdx.NY]
		)
		if absf(an_norm.length() - 1.0) > 0.001 or an_norm.distance_to(fd_norm) > 0.005:
			failures.append("FALLO normal analitica Bezier no coincide con derivada numerica")

static func _check_all_archetypes_valid_chassis_meshes(failures: Array[String]) -> void:
	var prof := BezierBodyProfile.new()
	for arch_id in range(BezierBodyProfile.ARCHETYPE_COUNT):
		prof.configure(arch_id)
		var mesh := BezierChassisBuilder.build_chassis_mesh(prof)
		if mesh == null or mesh.get_surface_count() != 1:
			failures.append("FALLO malla Bezier invalida para arquetipo %d" % arch_id)
			continue
		var arr := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if verts.size() < 50 or idxs.size() % 3 != 0:
			failures.append("FALLO conteo de vertices/indices en arquetipo %d" % arch_id)
		if absf(norms[10].length() - 1.0) > 0.01:
			failures.append("FALLO normal no unitaria en malla Bezier %d" % arch_id)

static func _check_prewarmer_cache_and_instance_isolation(failures: Array[String]) -> void:
	var pw := VehicleMeshPrewarmer.new()
	var count := pw.prewarm_all_archetypes()
	if count != BezierBodyProfile.ARCHETYPE_COUNT:
		failures.append("FALLO prewarmer no cacheo los 5 arquetipos")
	var inst_a := pw.instantiate_deformable_copy(BezierBodyProfile.Archetype.SEDAN)
	var inst_b := pw.instantiate_deformable_copy(BezierBodyProfile.Archetype.SEDAN)
	var arr_a := inst_a.surface_get_arrays(0)
	var verts_a: PackedVector3Array = arr_a[Mesh.ARRAY_VERTEX]
	var orig_y := verts_a[15].y
	verts_a[15] = Vector3(verts_a[15].x, orig_y - 0.35, verts_a[15].z)
	var arr_b := inst_b.surface_get_arrays(0)
	var verts_b: PackedVector3Array = arr_b[Mesh.ARRAY_VERTEX]
	if not is_equal_approx(verts_b[15].y, orig_y):
		failures.append("FALLO mutacion de vertices filtro hacia instancia hermana")
	pw.clear_cache()

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var prof := BezierBodyProfile.new()
	prof.configure(BezierBodyProfile.Archetype.PICKUP)
	var buf := BezierBodyProfile.create_eval_buffer()
	prof.evaluate_profile(buf, NAN)
	if is_nan(buf[BezierBodyProfile.EvalIdx.Z]) or is_inf(buf[BezierBodyProfile.EvalIdx.NY]):
		failures.append("FALLO sanitizacion NAN/INF en BezierBodyProfile")
	var pw := VehicleMeshPrewarmer.new()
	var safe_mesh := pw.instantiate_deformable_copy(99, Vector3(NAN, INF, -5.0))
	if safe_mesh == null or safe_mesh.get_surface_count() != 1:
		failures.append("FALLO prewarmer con escala NAN/INF")
	pw.clear_cache()

## Con escala no uniforme: normales unitarias y cada cara mirando hacia fuera
## (en Godot la cara frontal va en sentido horario, así que su producto cruz
## apunta en contra de la normal).
static func _check_faces_look_outwards(failures: Array[String]) -> void:
	var pw := VehicleMeshPrewarmer.new()
	for arch_id in range(BezierBodyProfile.ARCHETYPE_COUNT):
		var mesh := pw.instantiate_deformable_copy(arch_id, Vector3(1.2, 0.8, 1.1))
		var arr := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var inverted := 0
		var not_unit := 0
		for n in norms:
			not_unit += int(absf(n.length() - 1.0) > 0.01)
		for t in range(0, idxs.size(), 3):
			var a := verts[idxs[t]]
			var face := (verts[idxs[t + 1]] - a).cross(verts[idxs[t + 2]] - a)
			var normal := norms[idxs[t]] + norms[idxs[t + 1]] + norms[idxs[t + 2]]
			inverted += int(face.length() > 0.00001 and face.dot(normal) > 0.0)
		if inverted > 0 or not_unit > 0:
			failures.append("FALLO arquetipo %d: %d caras invertidas, %d normales no unitarias"
				% [arch_id, inverted, not_unit])
	pw.clear_cache()
