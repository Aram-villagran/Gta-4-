class_name H6DeformationChecks
extends RefCounted

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_six_zones_and_mechanical_penalties(failures)
	_check_four_glass_panes_progression(failures)
	_check_gaussian_deformation_and_normals(failures)
	_check_nan_inf_sanitization(failures)
	return failures

static func _check_six_zones_and_mechanical_penalties(failures: Array[String]) -> void:
	var zones := VehicleZoneDamage.create_zone_array()
	var z_front := VehicleZoneDamage.classify_local_impact(Vector3(0.0, -0.1, -2.2))
	var z_hood := VehicleZoneDamage.classify_local_impact(Vector3(0.0, 0.35, -1.8))
	var z_right := VehicleZoneDamage.classify_local_impact(Vector3(0.95, 0.0, 0.1))
	if z_front != VehicleZoneDamage.Zone.FRONT_BUMPER or z_hood != VehicleZoneDamage.Zone.HOOD_ENGINE:
		failures.append("FALLO clasificacion zona delantera/cofre")
	if z_right != VehicleZoneDamage.Zone.RIGHT_SIDE:
		failures.append("FALLO clasificacion costado derecho")
	VehicleZoneDamage.apply_impact_impulse(zones, Vector3(0.95, 0.0, 0.1), 3200.0)
	VehicleZoneDamage.apply_impact_impulse(zones, Vector3(0.0, 0.35, -1.8), 4200.0)
	var pen := VehicleZoneDamage.compute_mechanical_penalties(zones)
	if float(pen["steer_pull"]) <= 0.0:
		failures.append("FALLO golpe lateral derecho debe desviar direccion a la derecha")
	if float(pen["engine_power_mult"]) >= 0.85 or not bool(pen["radiator_leaking"]):
		failures.append("FALLO dano de motor/radiador no penaliza rendimiento")
	VehicleZoneDamage.reset_zones(zones)
	if not is_equal_approx(zones[VehicleZoneDamage.Zone.HOOD_ENGINE], 0.0):
		failures.append("FALLO reset_zones no limpio dano")

static func _check_four_glass_panes_progression(failures: Array[String]) -> void:
	var stress := VehicleGlassState.create_glass_stress()
	var hit_pos := Vector3(0.0, 0.45, -0.9)
	var mask1 := VehicleGlassState.apply_impact_to_glass(stress, hit_pos, 2200.0)
	var cond1 := VehicleGlassState.get_pane_condition(stress[VehicleGlassState.Pane.WINDSHIELD])
	if mask1 != 0 or cond1 != VehicleGlassState.Condition.CRACKED:
		failures.append("FALLO primer golpe moderado debe astillar parabrisas sin estallarlo")
	var mask2 := VehicleGlassState.apply_impact_to_glass(stress, hit_pos, 3200.0)
	var cond2 := VehicleGlassState.get_pane_condition(stress[VehicleGlassState.Pane.WINDSHIELD])
	if (mask2 & (1 << VehicleGlassState.Pane.WINDSHIELD)) == 0 or cond2 != VehicleGlassState.Condition.SHATTERED:
		failures.append("FALLO segundo golpe debe estallar parabrisas y emitir bitmask")
	var mask3 := VehicleGlassState.apply_impact_to_glass(stress, hit_pos, 3200.0)
	if (mask3 & (1 << VehicleGlassState.Pane.WINDSHIELD)) != 0:
		failures.append("FALLO cristal ya estallado no debe re-emitir evento de rotura")

static func _check_gaussian_deformation_and_normals(failures: Array[String]) -> void:
	var rest := PackedVector3Array([
		Vector3(0.0, 0.2, -2.0),
		Vector3(0.8, 0.2, -2.0),
		Vector3(0.0, 0.2, -1.2),
		Vector3(0.0, 0.85, 0.0)
	])
	var verts := rest.duplicate()
	var indices := PackedInt32Array([0, 2, 1])
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	for _i in range(12):
		MeshImpactDeformer.deform_vertices_gaussian(
			verts, rest, Vector3(0.0, 0.2, -2.0), Vector3(0.0, 0.0, 1.0), 0.12, 0.65
		)
	var dent_center := verts[0].distance_to(rest[0])
	if dent_center <= 0.15 or dent_center > MeshImpactDeformer.MAX_TOTAL_DENT_M + 0.001:
		failures.append("FALLO limite de abolladura gaussiana: %.3f" % dent_center)
	if verts[3] != rest[3]:
		failures.append("FALLO vertice protegido de cabina fue deformado")
	MeshImpactDeformer.recompute_smooth_normals(verts, indices, normals)
	if normals[0].is_equal_approx(Vector3.UP):
		failures.append("FALLO normales no se recalcularon tras abolladura")
	MeshImpactDeformer.restore_rest_shape(verts, rest)
	if verts[0] != rest[0]:
		failures.append("FALLO restore_rest_shape no restauro malla original")

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var zones := VehicleZoneDamage.create_zone_array()
	var res := VehicleZoneDamage.apply_impact_impulse(zones, Vector3(NAN, INF, -NAN), INF)
	if is_nan(float(res["zone_damage"])) or is_inf(float(res["delta"])):
		failures.append("FALLO sanitizacion NAN/INF en VehicleZoneDamage")
