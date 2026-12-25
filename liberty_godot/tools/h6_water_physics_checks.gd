class_name H6WaterPhysicsChecks
extends RefCounted

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_wave_height_and_analytical_normal(failures)
	_check_4point_buoyancy_equilibrium_and_sinking(failures)
	_check_pickup_vs_coupe_intake_and_hydrolock(failures)
	_check_nan_inf_sanitization(failures)
	return failures

static func _check_wave_height_and_analytical_normal(failures: Array[String]) -> void:
	var shore := HarborWaveSolver.get_default_shore_x()
	var dry_h := HarborWaveSolver.sample_water_height(shore - 12.0, 40.0, 3.5, shore)
	if not is_equal_approx(dry_h, HarborWaveSolver.SEA_LEVEL_Y):
		failures.append("FALLO nivel agua tierra adentro debe mantenerse en SEA_LEVEL_Y")
	var wx := shore + 28.0
	var wz := 65.0
	var t := 4.2
	var n := HarborWaveSolver.sample_water_normal(wx, wz, t, shore)
	if absf(n.length() - 1.0) > 0.001 or n.y <= 0.85:
		failures.append("FALLO normal analitica de ola invalida")
	var eps := 0.02
	var h_x1 := HarborWaveSolver.sample_water_height(wx + eps, wz, t, shore)
	var h_x0 := HarborWaveSolver.sample_water_height(wx - eps, wz, t, shore)
	var num_dx := (h_x1 - h_x0) / (2.0 * eps)
	var expected_nx := -num_dx / sqrt(num_dx * num_dx + 1.0)
	if absf(n.x - expected_nx) > 0.02:
		failures.append("FALLO derivada parcial analitica de normal no coincide")

static func _check_4point_buoyancy_equilibrium_and_sinking(failures: Array[String]) -> void:
	var shore := 475.0
	var crate_xf := Transform3D(Basis.IDENTITY, Vector3(510.0, HarborWaveSolver.SEA_LEVEL_Y - 0.15, 20.0))
	var crate_res := Buoyancy4PointSolver.evaluate_body_buoyancy(
		crate_xf, Vector3(2.0, -0.5, 0.0), Vector3.ZERO, Vector3(0.5, 0.5, 0.5), 1.0, 1.0, shore
	)
	var crate_fy := float(crate_res["force"].y)
	var crate_weight := 420.0 * Buoyancy4PointSolver.GRAVITY_MPS2
	if crate_fy <= crate_weight:
		failures.append("FALLO caja ligera debe flotar (empuje > peso)")
	var car_xf := Transform3D(Basis.IDENTITY, Vector3(510.0, HarborWaveSolver.SEA_LEVEL_Y - 0.85, 20.0))
	var car_res := Buoyancy4PointSolver.evaluate_body_buoyancy(
		car_xf, Vector3.ZERO, Vector3.ZERO, Vector3(0.95, 0.72, 2.25), 0.92, 1.0, shore
	)
	var car_weight := 1380.0 * Buoyancy4PointSolver.GRAVITY_MPS2
	if float(car_res["force"].y) >= car_weight or float(car_res["submerged_ratio"]) < 0.7:
		failures.append("FALLO vehiculo pesado debe hundirse parcialmente con empuje de Arquimedes")

static func _check_pickup_vs_coupe_intake_and_hydrolock(failures: Array[String]) -> void:
	var shore := 475.0
	var pickup := EngineSubmersionState.new()
	pickup.configure_for_archetype(1)
	var coupe := EngineSubmersionState.new()
	coupe.configure_for_archetype(3)
	var shallow_xf := Transform3D(Basis.IDENTITY, Vector3(495.0, HarborWaveSolver.SEA_LEVEL_Y - 0.52, 10.0))
	for _i in range(20):
		pickup.step_submersion(shallow_xf, 0.8, 0.1, 0.0, shore)
		coupe.step_submersion(shallow_xf, 0.8, 0.1, 0.0, shore)
	if pickup.engine_flooded or not coupe.engine_flooded:
		failures.append("FALLO pickup debe cruzar agua media mientras coupe bajo inunda motor")
	var dry_xf := Transform3D(Basis.IDENTITY, Vector3(100.0, 0.18, 10.0))
	coupe.step_submersion(dry_xf, 0.0, 0.5, 1.0, shore)
	if not coupe.engine_flooded or not is_equal_approx(coupe.get_water_power_multiplier(), 0.0):
		failures.append("FALLO motor con hydrolock debe permanecer apagado hasta reparar")
	coupe.reset_flood_state()
	if coupe.engine_flooded or not is_equal_approx(coupe.get_water_power_multiplier(), 1.0):
		failures.append("FALLO reset_flood_state no restauro motor")

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var h := HarborWaveSolver.sample_water_height(NAN, INF, -NAN, INF)
	var n := HarborWaveSolver.sample_water_normal(NAN, INF, -NAN, INF)
	if is_nan(h) or is_inf(h) or is_nan(n.x) or is_inf(n.y):
		failures.append("FALLO sanitizacion NAN/INF en HarborWaveSolver")
