class_name VulkanPlaytesterChecks
extends RefCounted
## Comprobaciones sin escena del bot: planificador, vigilantes y teclas.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Bot := preload("res://tools/playtester/auto_playtester_bot.gd")
const Planner := preload("res://tools/playtester/playtester_goal_planner.gd")
const Watchdogs := preload("res://tools/playtester/playtester_watchdogs.gd")


static func run_all() -> Array[String]:
	var failures: Array[String] = []
	_check_planner(failures)
	_check_steering(failures)
	_check_softlock(failures)
	_check_bounds(failures)
	_check_frame_times(failures)
	_check_keys(failures)
	return failures


static func _expect(failures: Array[String], ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


static func _check_planner(failures: Array[String]) -> void:
	var planner := Planner.new()
	planner.configure(2026)
	var buf := Planner.create_intent_buffer()
	var seen := {}
	for _i in range(12):
		seen[planner.target_district] = true
		_expect(failures, String(CityConfig.neighborhood_at(planner.target_world))
			== planner.target_district,
			"destino fuera de %s" % planner.target_district)
		for _step in range(40):
			planner.step_intent(buf, Vector3.ZERO, 0.4, 0.05)
			for value in buf:
				_expect(failures, absf(value) <= 1.001, "intención fuera de rango: %f" % value)
		planner.select_next_goal(Vector3.ZERO)
	_expect(failures, seen.size() == 4, "barrios elegidos: %s" % [seen.keys()])


## Con rumbo −Z, un destino al oeste pide girar a la izquierda (positivo).
static func _check_steering(failures: Array[String]) -> void:
	var planner := Planner.new()
	planner.configure(1)
	var buf := Planner.create_intent_buffer()
	planner.approach = Vector3(-20.0, 0.0, -20.0)
	planner.step_intent(buf, Vector3.ZERO, 0.0, 0.016)
	_expect(failures, buf[Planner.IntentIdx.STEER] > 0.5, "no gira a la izquierda")
	planner.approach = Vector3(20.0, 0.0, -20.0)
	planner.step_intent(buf, Vector3.ZERO, 0.0, 0.016)
	_expect(failures, buf[Planner.IntentIdx.STEER] < -0.5, "no gira a la derecha")
	planner.back_off()
	planner.step_intent(buf, Vector3.ZERO, 0.0, 0.016)
	_expect(failures, buf[Planner.IntentIdx.BRAKE] > 0.5
		and buf[Planner.IntentIdx.THROTTLE] == 0.0, "no retrocede tras un atasco")
	planner.approach = Vector3.INF
	planner.target_world = Vector3(100.0, 0.0, 5575.0)  # cruce de Chihuahua en (0, 5350)
	_expect(failures, planner._waypoint(Vector3(0.0, 0.0, 5353.0)) == Vector3(15.0, 0.0, 5350.0),
		"corta por la manzana en vez de seguir la calle")
	_expect(failures, planner._waypoint(Vector3(20.0, 0.0, 5365.0)) == Vector3(20.0, 0.0, 5350.0),
		"no sale a la calle más cercana")
	var pusher := Planner.new()
	pusher.configure(1)
	pusher.approach = Vector3(0.0, 0.0, -20.0)
	for _i in range(20):
		pusher.step_intent(buf, Vector3.ZERO, 0.0, 0.1)
	_expect(failures, buf[Planner.IntentIdx.BRAKE] > 0.5, "empuja una pared sin retroceder")


static func _check_softlock(failures: Array[String]) -> void:
	var dog := Watchdogs.new()
	dog.reset(Vector3.ZERO)
	var alerts := 0
	for _i in range(90):
		alerts += dog.evaluate_step(Vector3.ZERO, true, 0.1)
	_expect(failures, alerts == 1 and dog.softlock_count == 1, "atascos: %d" % alerts)
	_expect(failures, dog.evaluate_step(Vector3(3.0, 0.0, 0.0), true, 0.1) == 0,
		"alerta tras moverse")


static func _check_bounds(failures: Array[String]) -> void:
	var dog := Watchdogs.new()
	dog.reset(Vector3.ZERO)
	var sea := Vector3(-615.0, -4.0, 4950.0)
	_expect(failures, dog.evaluate_step(sea, false, 0.1) == 0, "la presa cuenta como caída")
	_expect(failures, dog.evaluate_step(Vector3(0.0, -200.0, 0.0), false, 0.1) == 0,
		"el club cuenta como caída")
	_expect(failures, dog.evaluate_step(Vector3(50.0, -6.0, 50.0), false, 0.1) == 2
		and dog.void_fall_count == 1, "caída en tierra sin detectar")
	_expect(failures, dog.evaluate_step(Vector3(NAN, 0.0, 0.0), false, 0.1) == 2
		and dog.nan_alert_count == 1, "NaN sin detectar")


static func _check_frame_times(failures: Array[String]) -> void:
	var dog := Watchdogs.new()
	for ms: float in [8.0, 22.5, 41.0]:
		dog.observe_frame_time_ms(ms)
	_expect(failures, dog.spikes_over_16ms == 2 and dog.spikes_over_33ms == 1,
		"tirones mal contados")


## Los cuadros de arranque suman en startup_warmup_ms y en nada más.
static func warmup_failures() -> Array[String]:
	var failures: Array[String] = []
	var dog := Watchdogs.new()
	dog.reset(Vector3.ZERO)
	for ms: float in [120.0, 66.0, 59.0, 8.0, 10.0]:
		dog.observe_session_frame(ms, 0.0, Vector3.INF, 0.0)
	var report := dog.build_summary_dict(1.0, 1)
	_expect(failures, report["startup_warmup_ms"] == 245.0,
		"arranque: %s ms" % report["startup_warmup_ms"])
	_expect(failures, report["frames"] == 2 and report["max_frame_ms"] == 10.0,
		"el arranque contamina las estadísticas")
	_expect(failures, report["spikes_over_33ms"] == 0 and report["spike_records"].is_empty(),
		"el arranque cuenta como pico")
	return failures


static func spike_log_failures() -> Array[String]:
	var failures: Array[String] = []
	var dog := Watchdogs.new()
	dog.reset(Vector3.ZERO)
	for _i in range(Watchdogs.WARMUP_FRAMES):
		dog.observe_session_frame(5.0, 0.0, Vector3.ZERO, 0.0)
	dog.observe_session_frame(33.0, 1.0, Vector3.ZERO, 0.0)
	dog.observe_session_frame(40.0, 2.0, Vector3.INF, 0.0)
	dog.note_screenshot()
	dog.observe_session_frame(8.0, 3.0, Vector3.ZERO, 0.0)
	for i in range(100):
		dog.observe_session_frame(50.0, 4.0 + i, Vector3(-38.0, 1.0, -25.0), 6.5)
	var text := JSON.stringify(dog.build_summary_dict(200.0, 1))
	var report: Dictionary = JSON.parse_string(text)
	var records: Array = report["spike_records"]
	_expect(failures, records.size() == Watchdogs.MAX_SPIKE_RECORDS
		and report["spikes_over_33ms"] == 101.0 and report["spike_records_dropped"] == 37.0,
		"registro sin acotar: %d" % records.size())
	_expect(failures, records[0]["frame_ms"] == 40.0 and records[0]["pos_x"] == null
		and not records[0]["after_screenshot"], "primer pico: %s" % [records[0]])
	_expect(failures, records[1] == {"time_s": 4.0, "frame_ms": 50.0, "pos_x": -38.0,
		"pos_z": -25.0, "speed_mps": 6.5, "after_screenshot": true},
		"pico tras captura: %s" % [records[1]])
	_expect(failures, not records[2]["after_screenshot"], "la captura marca más de 2 cuadros")
	return failures


static func _check_keys(failures: Array[String]) -> void:
	var bot := Bot.new()
	bot.setup_input()
	bot.keys.sync(&"forward", true)
	bot.keys.sync(&"handbrake", true)
	_expect(failures, bot.keys.held(&"forward") and bot.keys.held(&"handbrake"),
		"teclas sin pulsar")
	bot.release_all_actions()
	for key_name: StringName in [&"forward", &"handbrake", &"interact", &"fire"]:
		_expect(failures, not bot.keys.held(key_name), "%s sigue pulsada" % key_name)
	bot.free()
