class_name AutoPlaytesterBot
extends Node
## Juega solo durante un rato y deja un informe. Inactivo salvo con el argumento
## de usuario --bot-qa o la variable LIBERTY_BOT_QA=1.
## Opciones: --bot-duration=<segundos> y --bot-seed=<número>.

const CityConfig := preload("res://scripts/world/city_config.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")
const Planner := preload("res://tools/playtester/playtester_goal_planner.gd")
const Watchdogs := preload("res://tools/playtester/playtester_watchdogs.gd")
const Keys := preload("res://tools/playtester/playtester_input.gd")
const DEFAULT_DURATION_S := 900.0
const MIN_DURATION_S := 5.0
const SCREENSHOT_INTERVAL_S := 15.0
const REPORT_ROOT := "user://bot_qa_run"
const SAVE_SESSION := "res://scripts/world/save_session.gd"
const TURN_RATE := 2.5
const STEER_DEADZONE := 0.15
const CAR_SCAN_S := 1.0
const CAR_SCAN_RADIUS_M := 60.0
## Tras atascarse yendo hacia un coche, sigue a pie este rato en vez de insistir.
const CAR_COOLDOWN_S := 12.0

@export var enabled := false
@export var duration_s := DEFAULT_DURATION_S
@export var bot_seed := 2026

var planner := Planner.new()
var watchdogs := Watchdogs.new()
var keys: Keys = null
var saves_ok := 0
var saves_failed := 0
var cars_boarded := 0
var distance_m := 0.0
var _intent_buf: PackedFloat32Array = Planner.create_intent_buffer()
var _run_dir := REPORT_ROOT
var _save_session: GDScript = null
var _signals: Node = null
var _player: Node3D = null
var _car: Node3D = null
var _walk_s: float = 0.0
var _elapsed_s := 0.0
var _shot_timer_s := 0.0
var _scan_timer_s := 0.0
var _last_usec := 0
var _last_pos := Vector3.INF
var _covering := false


func _ready() -> void:
	if should_activate_from_cli():
		enabled = true
		_parse_cli_overrides()
	set_process(enabled)
	if enabled:
		_activate()


func should_activate_from_cli() -> bool:
	return OS.get_environment("LIBERTY_BOT_QA") == "1" \
		or OS.get_cmdline_user_args().has("--bot-qa")


func _parse_cli_overrides() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bot-duration="):
			duration_s = maxf(arg.get_slice("=", 1).to_float(), MIN_DURATION_S)
		elif arg.begins_with("--bot-seed="):
			bot_seed = arg.get_slice("=", 1).to_int()


func _activate() -> void:
	_run_dir = "%s/%d" % [REPORT_ROOT, int(Time.get_unix_time_from_system())]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_run_dir))
	_isolate_saves()
	setup_input()
	_save_session = load(SAVE_SESSION)
	_signals = get_tree().root.get_node_or_null(^"GlobalSignals")
	planner.configure(bot_seed)
	watchdogs.reset(Vector3.ZERO)
	print("[BOT] Activo %.0f s, semilla %d, informe en %s" % [
		duration_s, bot_seed, ProjectSettings.globalize_path(_run_dir)])


## La partida del bot no debe tocar los guardados ni los récords del jugador.
func _isolate_saves() -> void:
	var slots := get_tree().get_first_node_in_group(&"save_slots")
	if slots != null:
		slots.set(&"base_dir", _run_dir + "/saves")
		slots.set(&"active_slot", 0)
		slots.set(&"bound", true)
	var records := get_tree().root.get_node_or_null(^"RecordsManager")
	if records != null:
		records.call(&"set_path", _run_dir + "/records.json")


func setup_input() -> void:
	keys = Keys.new()


func release_all_actions() -> void:
	if keys != null:
		keys.release_all()


func _exit_tree() -> void:
	release_all_actions()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and keys != null:
		keys.forget()


## Tiempo real y no el delta del motor: la cámara lenta lo escala y el paso fijo lo oculta.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_usec) / 1000.0
	var measured := _last_usec > 0
	_last_usec = now
	if not measured:
		return
	var dt := minf(frame_ms / 1000.0, 0.25)
	_elapsed_s += frame_ms / 1000.0
	watchdogs.observe_session_frame(frame_ms, _elapsed_s, _last_pos, planner.speed)
	if _elapsed_s >= duration_s:
		_finish_session(0)
		return
	var actor := _find_actor(dt)
	if actor == null:
		return
	_drive(actor, dt)
	_shot_timer_s += dt
	if _shot_timer_s >= SCREENSHOT_INTERVAL_S:
		_shot_timer_s = 0.0
		_capture_screenshot("route")


## El coche que conduce el jugador, o el propio jugador si va a pie.
func _find_actor(dt: float) -> Node3D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	var car := get_tree().get_first_node_in_group(&"player_vehicle") as Node3D
	if car != null and car != _car:
		cars_boarded += 1
	if car == null and _car != null:
		_walk_s = CAR_COOLDOWN_S
	_car = car
	planner.driving = car != null
	_scan_timer_s -= dt
	if _scan_timer_s <= 0.0:
		_scan_timer_s = CAR_SCAN_S
		planner.approach = _nearest_car()
	if car != null:
		planner.approach = Vector3.INF
		return car
	return _player


func _nearest_car() -> Vector3:
	var best := Vector3.INF
	if _walk_s > 0.0 or _car != null or _player == null \
			or planner.current_goal == Planner.Goal.PROVOKE_AND_COVER:
		return best
	var best_dist := CAR_SCAN_RADIUS_M
	for vehicle: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if not VehicleAccess.can_board(vehicle):
			continue
		var at: Vector3 = (vehicle as Node3D).global_position
		var dist := at.distance_to(_player.global_position)
		if dist < best_dist:
			best_dist = dist
			best = at
	return best


## Muerto, subiendo a un coche o con un menú abierto no puede moverse: no es un atasco.
func _can_act() -> bool:
	if _player == null or _player.call(&"is_dead") or _player.call(&"is_boarding"):
		return false
	return _signals == null or not _signals.call(&"is_ui_blocking")


func _drive(actor: Node3D, dt: float) -> void:
	var pos := actor.global_position
	if not _can_act():
		release_all_actions()
		# El reloj sigue: congelado, repetiría la E y subiría y bajaría sin fin.
		planner.goal_elapsed_s += dt
		watchdogs.evaluate_step(pos, false, dt)
		return
	if pos.is_finite():
		watchdogs.record_district_visit(String(CityConfig.neighborhood_at(pos)))
		if _last_pos.is_finite():
			var moved := minf(pos.distance_to(_last_pos), 5.0)
			distance_m += moved
			planner.speed = lerpf(planner.speed, moved / maxf(dt, 0.001), 0.1)
		_last_pos = pos
	_walk_s -= dt
	planner.step_intent(_intent_buf, pos, actor.global_rotation.y, dt)
	_apply_intent(dt)
	var wants_motion := _intent_buf[Planner.IntentIdx.THROTTLE] > 0.1
	match watchdogs.evaluate_step(pos, wants_motion, dt):
		1:
			planner.select_next_goal(pos)
			planner.back_off()
			if not planner.driving:
				_walk_s = CAR_COOLDOWN_S
				planner.approach = Vector3.INF
			_capture_screenshot("unstuck")
		2:
			_capture_screenshot("critical")
			_finish_session(2)


func _on(intent: int) -> bool:
	return _intent_buf[intent] > 0.5


func _apply_intent(dt: float) -> void:
	var steer := _intent_buf[Planner.IntentIdx.STEER]
	var driving := planner.driving
	keys.sync(&"forward", _on(Planner.IntentIdx.THROTTLE))
	keys.sync(&"back", _on(Planner.IntentIdx.BRAKE))
	keys.sync(&"sprint", not driving and _on(Planner.IntentIdx.THROTTLE))
	keys.sync(&"left", driving and steer > STEER_DEADZONE)
	keys.sync(&"right", driving and steer < -STEER_DEADZONE)
	keys.sync(&"handbrake", _on(Planner.IntentIdx.HANDBRAKE))
	keys.sync(&"interact", _on(Planner.IntentIdx.INTERACT))
	keys.sync(Keys.FIRE, _on(Planner.IntentIdx.FIRE))
	if not driving:
		keys.look(-steer * TURN_RATE * dt / MouseLook.sensitivity())
	_sync_cover(not driving and _on(Planner.IntentIdx.COVER))
	if _on(Planner.IntentIdx.SAVE_PULSE):
		_save_roundtrip()


## La C alterna la cobertura: se pulsa al entrar y otra vez al salir.
func _sync_cover(want: bool) -> void:
	keys.sync(&"cover", want != _covering)
	_covering = want


## Guarda y vuelve a leer del disco. No restaura la partida, para no teletransportar.
func _save_roundtrip() -> void:
	var slots := get_tree().get_first_node_in_group(&"save_slots")
	var ok: bool = slots != null and _save_session.call(&"autosave", self)
	if ok:
		ok = bool(slots.call(&"load_slot", 0).get("ok", false))
	if ok:
		saves_ok += 1
	else:
		saves_failed += 1
		watchdogs.last_alert = "save_roundtrip_failed"


func _capture_screenshot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := get_viewport().get_texture().get_image()
	if image == null:
		return
	watchdogs.note_screenshot()
	image.save_png("%s/shot_%03d_%s.png" % [_run_dir, watchdogs.screenshots_taken, tag])
	# El coste de la captura no cuenta como tirón del juego.
	_last_usec = 0


func build_report() -> Dictionary:
	var report := watchdogs.build_summary_dict(_elapsed_s, bot_seed)
	report["distance_m"] = snappedf(distance_m, 0.1)
	report["goals_started"] = planner.cycle_count
	report["cars_boarded"] = cars_boarded
	report["saves_ok"] = saves_ok
	report["saves_failed"] = saves_failed
	return report


func _write_final_report() -> void:
	var text := JSON.stringify(build_report(), "\t")
	print("[BOT] Informe: ", text)
	var file := FileAccess.open(_run_dir + "/qa_report.json", FileAccess.WRITE)
	if file == null:
		push_error("El bot no pudo escribir el informe en %s" % _run_dir)
		return
	file.store_string(text)


func _finish_session(code: int) -> void:
	release_all_actions()
	set_process(false)
	_write_final_report()
	get_tree().quit(code)
