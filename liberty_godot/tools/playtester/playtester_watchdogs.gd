class_name PlaytesterWatchdogs
extends RefCounted
## Vigila atascos, caídas al vacío, coordenadas inválidas y tiempos de fotograma.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Planner := preload("res://tools/playtester/playtester_goal_planner.gd")
const STUCK_WINDOW_S := 8.0
const MIN_DISPLACEMENT_M := 0.65
const VOID_FLOOR_Y := -2.50
const HARBOR_MARGIN_M := 60.0
## El interior del club se construye muy por debajo del mapa (ClubTransition.CLUB_BUILD_Y).
const INTERIOR_Y := -200.0
const INTERIOR_HALF_HEIGHT := 40.0
const SPIKE_16MS := 16.67
const SPIKE_33MS := 33.33

var _anchor_pos: Vector3 = Vector3.ZERO
var _stuck_timer_s: float = 0.0
var _initialized: bool = false

var softlock_count: int = 0
var void_fall_count: int = 0
var nan_alert_count: int = 0
var frame_count: int = 0
var frame_sum_ms: float = 0.0
var frame_max_ms: float = 0.0
var spikes_over_16ms: int = 0
var spikes_over_33ms: int = 0
var screenshots_taken: int = 0
var visited_mask: int = 0
var last_alert: String = ""


func reset(start_pos: Vector3) -> void:
	_anchor_pos = start_pos
	_stuck_timer_s = 0.0
	_initialized = true
	softlock_count = 0
	void_fall_count = 0
	nan_alert_count = 0
	frame_count = 0
	frame_sum_ms = 0.0
	frame_max_ms = 0.0
	spikes_over_16ms = 0
	spikes_over_33ms = 0
	screenshots_taken = 0
	visited_mask = 0
	last_alert = ""


func record_district_visit(district_name: String) -> void:
	match district_name:
		"centro":
			visited_mask |= 1
		"residencial":
			visited_mask |= 2
		"industrial":
			visited_mask |= 4
		"puerto":
			visited_mask |= 8


func count_visited_districts() -> int:
	var c := 0
	for bit in range(4):
		if (visited_mask & (1 << bit)) != 0:
			c += 1
	return c


func observe_frame_time_ms(dt_ms: float) -> void:
	if is_nan(dt_ms) or is_inf(dt_ms) or dt_ms <= 0.0:
		return
	frame_count += 1
	frame_sum_ms += dt_ms
	frame_max_ms = maxf(frame_max_ms, dt_ms)
	if dt_ms > SPIKE_16MS:
		spikes_over_16ms += 1
	if dt_ms > SPIKE_33MS:
		spikes_over_33ms += 1


func _check_critical_bounds(actor_pos: Vector3) -> bool:
	if is_nan(actor_pos.x) or is_nan(actor_pos.y) or is_nan(actor_pos.z):
		nan_alert_count += 1
		last_alert = "nan_coordinates"
		return true
	if is_inf(actor_pos.x) or is_inf(actor_pos.y) or is_inf(actor_pos.z):
		nan_alert_count += 1
		last_alert = "inf_coordinates"
		return true
	var inside := absf(actor_pos.y - INTERIOR_Y) < INTERIOR_HALF_HEIGHT
	if actor_pos.y < VOID_FLOOR_Y and not inside \
			and not CityConfig.over_water(actor_pos, HARBOR_MARGIN_M):
		void_fall_count += 1
		last_alert = "void_fall_inland_y_%.2f" % actor_pos.y
		return true
	return false


func evaluate_step(actor_pos: Vector3, wants_motion: bool, delta: float) -> int:
	if _check_critical_bounds(actor_pos):
		return 2
	var dt := clampf(Planner.sanitize_float(delta, 0.016), 0.0, 0.25)
	if not _initialized or not wants_motion:
		_anchor_pos = actor_pos
		_stuck_timer_s = 0.0
		_initialized = true
		return 0
	var moved := Vector2(actor_pos.x - _anchor_pos.x, actor_pos.z - _anchor_pos.z).length()
	if moved >= MIN_DISPLACEMENT_M:
		_anchor_pos = actor_pos
		_stuck_timer_s = 0.0
		return 0
	_stuck_timer_s += dt
	if _stuck_timer_s >= STUCK_WINDOW_S:
		softlock_count += 1
		_stuck_timer_s = 0.0
		_anchor_pos = actor_pos
		last_alert = "softlock_recovery_at_%.1f_%.1f" % [actor_pos.x, actor_pos.z]
		return 1
	return 0


func build_summary_dict(elapsed_s: float, seed_val: int) -> Dictionary:
	var avg_ms := (frame_sum_ms / float(frame_count)) if frame_count > 0 else 0.0
	return {
		"seed": seed_val,
		"elapsed_s": snappedf(elapsed_s, 0.01),
		"frames": frame_count,
		"avg_frame_ms": snappedf(avg_ms, 0.01),
		"max_frame_ms": snappedf(frame_max_ms, 0.01),
		"spikes_over_16ms": spikes_over_16ms,
		"spikes_over_33ms": spikes_over_33ms,
		"districts_visited": count_visited_districts(),
		"softlock_recoveries": softlock_count,
		"void_falls": void_fall_count,
		"nan_alerts": nan_alert_count,
		"screenshots_taken": screenshots_taken,
		"last_alert": last_alert
	}
