class_name H6WaterPhysicsChecks
extends RefCounted
## Olas, flotación en cuatro puntos y toma de aire, sobre la presa El Rejón.

const LAKE := 0
const SHORE_X := -490.0
const LANE_Z := 4950.0

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_wave_height(failures)
	_check_4point_buoyancy_equilibrium_and_sinking(failures)
	_check_pickup_vs_coupe_intake_and_hydrolock(failures)
	_check_nan_inf_sanitization(failures)
	return failures

static func _check_wave_height(failures: Array[String]) -> void:
	var level := HarborWaveSolver.rest_level(LAKE)
	if HarborWaveSolver.is_in_water_zone(Vector3(SHORE_X + 12.0, level, LANE_Z), LAKE):
		failures.append("FALLO tierra adentro cuenta como agua")
	var highest := -INF
	var lowest := INF
	for step in 60:
		var height := HarborWaveSolver.sample_water_height(SHORE_X - 125.0, LANE_Z, step * 0.25, LAKE)
		highest = maxf(highest, height)
		lowest = minf(lowest, height)
	if highest - lowest < 0.02 or highest - level > 0.5 or level - lowest > 0.5:
		failures.append("FALLO el oleaje de la presa no se mueve en torno a su nivel (%.2f a %.2f)" % [lowest, highest])


static func _check_4point_buoyancy_equilibrium_and_sinking(failures: Array[String]) -> void:
	var level := HarborWaveSolver.rest_level(LAKE)
	var crate_xf := Transform3D(Basis.IDENTITY, Vector3(-615.0, level - 0.15, LANE_Z))
	var crate_res := Buoyancy4PointSolver.evaluate_body_buoyancy(
		crate_xf, Vector3(2.0, -0.5, 0.0), Vector3.ZERO, Vector3(0.5, 0.5, 0.5), 1.0, 1.0, LAKE
	)
	var crate_fy := float(crate_res["force"].y)
	var crate_weight := 420.0 * Buoyancy4PointSolver.GRAVITY_MPS2
	if crate_fy <= crate_weight:
		failures.append("FALLO caja ligera debe flotar (empuje > peso)")
	var car_xf := Transform3D(Basis.IDENTITY, Vector3(-615.0, level - 0.85, LANE_Z))
	var car_res := Buoyancy4PointSolver.evaluate_body_buoyancy(
		car_xf, Vector3.ZERO, Vector3.ZERO, Vector3(0.95, 0.72, 2.25), 0.92, 1.0, LAKE
	)
	var car_weight := 1380.0 * Buoyancy4PointSolver.GRAVITY_MPS2
	if float(car_res["force"].y) >= car_weight or float(car_res["submerged_ratio"]) < 0.7:
		failures.append("FALLO vehiculo pesado debe hundirse parcialmente con empuje de Arquimedes")

static func _check_pickup_vs_coupe_intake_and_hydrolock(failures: Array[String]) -> void:
	var level := HarborWaveSolver.rest_level(LAKE)
	var pickup := EngineSubmersionState.new()
	pickup.configure_for_archetype(1)
	var coupe := EngineSubmersionState.new()
	coupe.configure_for_archetype(3)
	var shallow_xf := Transform3D(Basis.IDENTITY, Vector3(-615.0, level - 0.52, LANE_Z))
	for _i in range(20):
		pickup.step_submersion(shallow_xf, 0.8, 0.1, 0.0, LAKE)
		coupe.step_submersion(shallow_xf, 0.8, 0.1, 0.0, LAKE)
	if pickup.engine_flooded or not coupe.engine_flooded:
		failures.append("FALLO pickup debe cruzar agua media mientras coupe bajo inunda motor")
	var dry_xf := Transform3D(Basis.IDENTITY, Vector3(16.0, 0.18, LANE_Z))
	coupe.step_submersion(dry_xf, 0.0, 0.5, 1.0, LAKE)
	if not coupe.engine_flooded or not is_equal_approx(coupe.get_water_power_multiplier(), 0.0):
		failures.append("FALLO motor con hydrolock debe permanecer apagado hasta reparar")
	coupe.reset_flood_state()
	if coupe.engine_flooded or not is_equal_approx(coupe.get_water_power_multiplier(), 1.0):
		failures.append("FALLO reset_flood_state no restauro motor")

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var h := HarborWaveSolver.sample_water_height(NAN, INF, -NAN, LAKE)
	if is_nan(h) or is_inf(h):
		failures.append("FALLO sanitizacion NAN/INF en HarborWaveSolver")
