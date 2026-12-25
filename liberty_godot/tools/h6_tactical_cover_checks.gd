class_name H6TacticalCoverChecks
extends RefCounted

const Solver := preload("res://scripts/combat/cover_spot_solver.gd")
const Controller := preload("res://scripts/combat/tactical_cover_controller.gd")
const Resolver := preload("res://scripts/combat/cover_fire_resolver.gd")

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_low_vs_high_cover_classification_and_scoring(failures)
	_check_cover_engagement_peek_and_flank_break(failures)
	_check_ballistic_interception_and_friendly_fire(failures)
	_check_code4_squad_spacing_and_nan_sanitization(failures)
	return failures

static func _check_low_vs_high_cover_classification_and_scoring(failures: Array[String]) -> void:
	if Solver.classify_obstacle_height(0.30) != Solver.CoverType.NONE:
		failures.append("FALLO obstaculo bajo 0.30m no debe dar cobertura")
	if Solver.classify_obstacle_height(0.95) != Solver.CoverType.LOW_CROUCH:
		failures.append("FALLO muro 0.95m debe ser LOW_CROUCH")
	if Solver.classify_obstacle_height(2.40) != Solver.CoverType.HIGH_CORNER:
		failures.append("FALLO esquina 2.40m debe ser HIGH_CORNER")
	var buf := Solver.create_eval_buffer()
	Solver.evaluate_candidate_spot(
		buf, Vector3(10.0, 0.0, 10.0), Vector3(0.0, 0.0, -1.0), 1.0,
		Vector3(10.0, 0.0, 12.0), Vector3(10.0, 0.0, -6.0), 1.0
	)
	if buf[Solver.EvalIdx.VALID] < 0.5 or buf[Solver.EvalIdx.SCORE] <= 0.5:
		failures.append("FALLO cobertura frontal valida rechazada")
	Solver.evaluate_candidate_spot(
		buf, Vector3(10.0, 0.0, 10.0), Vector3(0.0, 0.0, -1.0), 1.0,
		Vector3(10.0, 0.0, 12.0), Vector3(10.0, 0.0, 26.0), 1.0
	)
	if buf[Solver.EvalIdx.VALID] > 0.5:
		failures.append("FALLO cobertura con amenaza por la espalda debe invalidarse")

static func _check_cover_engagement_peek_and_flank_break(failures: Array[String]) -> void:
	var ctrl := Controller.new()
	var ok := ctrl.engage_cover(
		Solver.CoverType.HIGH_CORNER, Vector3(5.0, 0.0, 5.0), Vector3(0.0, 0.0, -1.0), 1.0
	)
	if not ok or not is_equal_approx(ctrl.get_exposure_factor(), Controller.EXPOSURE_TUCKED):
		failures.append("FALLO estado agachado/cubierto inicial incorrecto")
	if ctrl.get_weapon_spread_multiplier() >= 1.0:
		failures.append("FALLO cobertura debe mejorar estabilidad/dispersion de disparo")
	ctrl.set_peeking(true)
	if not is_equal_approx(ctrl.get_exposure_factor(), Controller.EXPOSURE_PEEKING):
		failures.append("FALLO estado peek-and-fire no actualiza exposicion")
	if not ctrl.update_against_threat(Vector3(5.0, 0.0, -12.0)):
		failures.append("FALLO amenaza frontal debe mantener cobertura activa")
	if ctrl.update_against_threat(Vector3(20.0, 0.0, 6.0)):
		failures.append("FALLO flanqueo lateral (>65 grados) debe romper cobertura")

static func _check_ballistic_interception_and_friendly_fire(failures: Array[String]) -> void:
	var ctrl := Controller.new()
	ctrl.engage_cover(
		Solver.CoverType.LOW_CROUCH, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 1.0
	)
	var shooter := Vector3(0.0, 0.0, -15.0)
	var dmg_tucked := Resolver.compute_effective_damage(40.0, ctrl, shooter)
	if not is_equal_approx(dmg_tucked, 0.0):
		failures.append("FALLO disparo frontal debe ser bloqueado cuando esta cubierto")
	ctrl.set_peeking(true)
	var dmg_peek := Resolver.compute_effective_damage(40.0, ctrl, shooter)
	if dmg_peek <= 0.0 or dmg_peek >= 40.0:
		failures.append("FALLO disparo al asomarse debe aplicar exposicion parcial")
	ctrl.set_peeking(false)
	var dmg_behind := Resolver.compute_effective_damage(40.0, ctrl, -shooter)
	if not is_equal_approx(dmg_behind, 40.0):
		failures.append("FALLO disparo por la espalda debe hacer el daño entero")
	var allies := PackedVector3Array([Vector3(0.0, 0.0, -7.0)])
	if Resolver.is_line_of_fire_clear(Vector3.ZERO, shooter, allies, 1):
		failures.append("FALLO corredor de fuego amigo bloqueado no fue detectado")

static func _check_code4_squad_spacing_and_nan_sanitization(failures: Array[String]) -> void:
	var occupied := PackedVector3Array([Vector3(4.0, 0.0, 4.0), Vector3(9.0, 0.0, 4.0)])
	if Controller.is_spot_available_for_squad(Vector3(5.0, 0.0, 4.2), occupied, 2):
		failures.append("FALLO unidades tacticas CODIGO 4+ no deben apilarse (<2.2m)")
	if not Controller.is_spot_available_for_squad(Vector3(14.0, 0.0, 4.0), occupied, 2):
		failures.append("FALLO punto separado (>=2.2m) debe quedar libre para escuadra")
	var buf := Solver.create_eval_buffer()
	Solver.evaluate_candidate_spot(
		buf, Vector3(NAN, INF, 0.0), Vector3(NAN, 0.0, -1.0), INF, Vector3.ZERO, Vector3(0.0, 0.0, -10.0)
	)
	if is_nan(buf[Solver.EvalIdx.SCORE]) or is_inf(buf[Solver.EvalIdx.ANCHOR_X]):
		failures.append("FALLO sanitizacion NAN/INF en Solver")
