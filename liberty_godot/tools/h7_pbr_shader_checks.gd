class_name H7PbrShaderChecks
extends RefCounted

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_shader_resource_and_material_builder(failures)
	_check_flake_clamping_prevents_dark_speckle(failures)
	_check_district_dirt_and_six_zone_scratches(failures)
	_check_nan_inf_sanitization(failures)
	return failures

static func _check_shader_resource_and_material_builder(failures: Array[String]) -> void:
	if not ResourceLoader.exists(AutomotivePbrMaterialSolver.SHADER_PATH):
		failures.append("FALLO no existe liberty_automotive_clearcoat.gdshader")
		return
	var mat := AutomotivePbrMaterialSolver.build_clearcoat_material(
		Color(0.08, 0.28, 0.14, 1.0),
		AutomotivePbrMaterialSolver.FinishPreset.METALLIC_SHOWROOM,
		"Centro"
	)
	if mat == null or mat.shader == null:
		failures.append("FALLO ShaderMaterial automotriz nulo")
		return
	var cc := float(mat.get_shader_parameter("u_clearcoat"))
	if cc < 0.85:
		failures.append("FALLO clearcoat showroom debe ser >= 0.85")

static func _check_flake_clamping_prevents_dark_speckle(failures: Array[String]) -> void:
	var buf := AutomotivePbrMaterialSolver.create_param_buffer()
	for preset in range(5):
		AutomotivePbrMaterialSolver.evaluate_finish_params(buf, preset, "Industrial")
		var flake := buf[AutomotivePbrMaterialSolver.ParamIdx.FLAKE_STRENGTH]
		if flake > AutomotivePbrMaterialSolver.MAX_SAFE_FLAKE_STRENGTH:
			failures.append("FALLO flake_strength excesivo provoca moteado oscuro en preset %d" % preset)

static func _check_district_dirt_and_six_zone_scratches(failures: Array[String]) -> void:
	var panel := MeshInstance3D.new()
	var nodes: Array[GeometryInstance3D] = [panel]
	var wear := VehicleSurfaceWearController.new()
	wear.reset_clean()
	for _step in range(120):
		wear.step_wear(18.0, "Industrial", 0.5)
	wear.set_zone_damages(0.75, 0.40, 0.10, 0.0, 0.25, 0.60)
	if not wear.apply_to_material(nodes):
		failures.append("FALLO VehicleSurfaceWearController no sincronizo parametros sucios")
	if wear.apply_to_material(nodes):
		failures.append("FALLO sincronizacion redundante sin cambios debe retornar false")
	var f_vec: Vector3 = panel.get_instance_shader_parameter(&"u_zone_damage_front")
	panel.free()
	if not is_equal_approx(f_vec.x, 0.75):
		failures.append("FALLO mapeo de dano frontal izquierdo hacia u_zone_damage_front")

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var mat := AutomotivePbrMaterialSolver.build_clearcoat_material(
		Color(NAN, INF, -2.0, 1.0), 99, "Desconocido"
	)
	var col: Color = mat.get_shader_parameter("u_base_color")
	if is_nan(col.r) or is_inf(col.g) or col.b < 0.0:
		failures.append("FALLO sanitizacion NAN/INF en color automotriz")
	var wear := VehicleSurfaceWearController.new()
	wear.step_wear(NAN, "Puerto", INF)
	wear.set_zone_damages(NAN, INF, -3.0, 2.5, 0.0, 0.0)
	if is_nan(wear.current_dirt) or is_nan(wear.zone_front.x) or wear.zone_rear.x > 1.0:
		failures.append("FALLO sanitizacion NAN/INF en VehicleSurfaceWearController")
