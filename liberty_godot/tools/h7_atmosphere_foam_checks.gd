class_name H7AtmosphereFoamChecks
extends RefCounted

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_mexican_atmosphere_day_golden_night(failures)
	_check_harbor_foam_shoreline_and_crests(failures)
	_check_police_strobe_and_lod_budget(failures)
	_check_nan_inf_sanitization(failures)
	return failures

static func _check_mexican_atmosphere_day_golden_night(failures: Array[String]) -> void:
	var buf := MexicanAtmosphereSolver.create_output_buffer()
	MexicanAtmosphereSolver.evaluate_atmosphere(buf, 12.0, "Centro")
	if buf[MexicanAtmosphereSolver.OutIdx.SUN_ENERGY] < 1.2 or buf[MexicanAtmosphereSolver.OutIdx.HEADLIGHTS_ON] > 0.5:
		failures.append("FALLO mediodia debe tener sol alto y faros apagados")
	MexicanAtmosphereSolver.evaluate_atmosphere(buf, 17.5, "Puerto")
	if buf[MexicanAtmosphereSolver.OutIdx.SUN_R] <= buf[MexicanAtmosphereSolver.OutIdx.SUN_B]:
		failures.append("FALLO hora dorada debe emitir luz calida R > B")
	MexicanAtmosphereSolver.evaluate_atmosphere(buf, 2.0, "Industrial")
	if buf[MexicanAtmosphereSolver.OutIdx.HEADLIGHTS_ON] < 0.5 or buf[MexicanAtmosphereSolver.OutIdx.SUN_ENERGY] > 0.2:
		failures.append("FALLO madrugada debe encender faros y bajar energia solar")

static func _check_harbor_foam_shoreline_and_crests(failures: Array[String]) -> void:
	var shore_f := HarborFoamSolver.evaluate_foam_intensity(477.0, 10.0, 0.4, 0.22, 0.24)
	var deep_trough_f := HarborFoamSolver.evaluate_foam_intensity(560.0, 10.0, 0.4, -0.22, 0.24)
	if shore_f <= deep_trough_f or shore_f < 0.55:
		failures.append("FALLO espuma costera en Puerto debe superar ampliamente el valle mar adentro")
	if not ResourceLoader.exists("res://shaders/world/liberty_harbor_foam.gdshader"):
		failures.append("FALLO no existe liberty_harbor_foam.gdshader")

static func _check_police_strobe_and_lod_budget(failures: Array[String]) -> void:
	var ctrl := VehicleLightingController.new()
	ctrl.configure_role(true)
	ctrl.siren_active = true
	ctrl.headlights_enabled = true
	ctrl.braking = true
	var buf := VehicleLightingController.create_light_buffer()
	ctrl.step_lights(buf, 0.04, 100.0)
	var red_first := buf[VehicleLightingController.LightIdx.SIREN_RED_ENERGY]
	ctrl.step_lights(buf, 0.12, 3600.0)
	var blue_second := buf[VehicleLightingController.LightIdx.SIREN_BLUE_ENERGY]
	if red_first <= 0.1 or blue_second <= 0.1:
		failures.append("FALLO alternancia roja/azul de torreta policial")
	if buf[VehicleLightingController.LightIdx.ALLOW_DYNAMIC_LIGHT] > 0.5:
		failures.append("FALLO luces dinamicas deben apagarse a > 45 m de camara")

static func _check_nan_inf_sanitization(failures: Array[String]) -> void:
	var atm := MexicanAtmosphereSolver.create_output_buffer()
	MexicanAtmosphereSolver.evaluate_atmosphere(atm, NAN, "Desconocido")
	if is_nan(atm[MexicanAtmosphereSolver.OutIdx.SUN_ENERGY]) or is_inf(atm[MexicanAtmosphereSolver.OutIdx.FOG_DENSITY]):
		failures.append("FALLO sanitizacion NAN/INF en MexicanAtmosphereSolver")
	var foam := HarborFoamSolver.evaluate_foam_intensity(NAN, INF, NAN, INF, 0.0)
	if is_nan(foam) or is_inf(foam) or foam < 0.0 or foam > 1.0:
		failures.append("FALLO sanitizacion NAN/INF en HarborFoamSolver")
