class_name PlaytesterGoalPlanner
extends RefCounted
## Elige objetivos del bot y los traduce a intenciones de control (sin tocar Input).

const CityConfig := preload("res://scripts/world/city_config.gd")
enum Goal {
	EXPLORE_DISTRICT = 0,
	DRIVE_ROUTE = 1,
	PROVOKE_AND_COVER = 2,
	HARBOR_WATER_TEST = 3,
	PERSISTENCE_ROUNDTRIP = 4,
	CHAOS_FUZZ = 5
}

enum IntentIdx {
	THROTTLE = 0,
	BRAKE = 1,
	STEER = 2,
	HANDBRAKE = 3,
	INTERACT = 4,
	COVER = 5,
	FIRE = 6,
	SAVE_PULSE = 7
}

const INTENT_BUFFER_SIZE := 8
const GOAL_MAX_DURATION_S := 28.0
const ARRIVAL_RADIUS_M := 14.0
const BACKOFF_S := 1.5
const BOARD_RADIUS_M := 4.0
## Medio ancho de calle con margen: más cerca del eje que esto ya está en ella.
const LANE_M := 6.0
const LOOK_AHEAD_M := 15.0
const CRUISE_SPEED := 14.0
const TURN_SPEED := 7.0
## Empujando este rato sin avanzar, retrocede girando y sale recto un momento.
const BLOCKED_S := 1.5
const BLOCKED_SPEED := 0.6
const DETOUR_S := 1.5
## Bloqueos seguidos en el mismo sitio antes de dejar el coche y seguir a pie.
const MAX_BLOCKS := 4
const SAME_SPOT_M := 15.0
## Objetivos seguidos hacia un mismo barrio antes de pasar al siguiente: a pie no
## da tiempo a cruzar la ciudad en uno solo.
const GOALS_PER_DISTRICT := 2
const BLOCK_TRIES := 48

var rng := RandomNumberGenerator.new()
var current_goal: int = Goal.EXPLORE_DISTRICT
var goal_elapsed_s: float = 0.0
var target_world: Vector3 = Vector3.ZERO
var target_district: String = "centro"
var cycle_count: int = 0
## Los fija el bot: si va al volante y dónde está el coche libre más cercano.
var driving := false
var approach := Vector3.INF
var speed := 0.0
var _district_turn: int = 0
var _goals_in_district: int = 0
var _backoff_s: float = 0.0
var _detour_s: float = 0.0
var _blocked_s: float = 0.0
var _blocks := 0
var _blocked_at := Vector3.INF
var _backoff_side := 0.5
var _save_pending := false
var _fuzz_timer_s: float = 0.0
var _fuzz_mode: int = 0


static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value


static func create_intent_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(INTENT_BUFFER_SIZE)
	buf.fill(0.0)
	return buf


func configure(seed_val: int) -> void:
	rng.seed = seed_val
	cycle_count = 0
	_district_turn = 0
	_goals_in_district = 0
	select_next_goal(Vector3.ZERO)


## Tras un atasco: marcha atrás un momento antes de seguir.
func back_off() -> void:
	_backoff_s = BACKOFF_S
	_detour_s = DETOUR_S
	_blocked_s = 0.0
	_backoff_side = -_backoff_side


## Cruce más cercano a la manzana más próxima del barrio, entre varias al azar.
func _pick_target(district: int, from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var best_dist := INF
	for _i in range(BLOCK_TRIES):
		var col := rng.randi_range(CityConfig.COLS_MIN, CityConfig.COLS_MAX)
		var row := rng.randi_range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX)
		if CityConfig.district_index(col, row) != district:
			continue
		var center := CityConfig.block_center(col, row)
		var dist := Vector2(center.x - from.x, center.z - from.z).length()
		if dist < best_dist and dist > CityConfig.PITCH:
			best_dist = dist
			best = center
	return snap_to_crossing(best)


## Igual que CityConfig.nearest_crossing, pero sin recorrer todos los cruces.
static func snap_to_crossing(pos: Vector3) -> Vector3:
	var col := clampi(roundi((pos.x - CityConfig.STREET_X0) / CityConfig.PITCH),
		CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1)
	var row := clampi(roundi((pos.z - CityConfig.STREET_Z0) / CityConfig.PITCH),
		CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1)
	return Vector3(CityConfig.STREET_X0 + col * CityConfig.PITCH, pos.y,
		CityConfig.STREET_Z0 + row * CityConfig.PITCH)


func select_next_goal(current_pos: Vector3) -> void:
	current_goal = cycle_count % Goal.size()
	cycle_count += 1
	goal_elapsed_s = 0.0
	_fuzz_timer_s = 0.0
	_fuzz_mode = 0
	_save_pending = current_goal == Goal.PERSISTENCE_ROUNDTRIP
	var district := _district_turn % CityConfig.NEIGHBORHOODS.size()
	if current_goal == Goal.HARBOR_WATER_TEST:
		district = CityConfig.PUERTO
		target_world = Vector3(CityConfig.HARBOR_WATER_X + 20.0, 0.0,
			rng.randf_range(-0.5, 0.5) * CityConfig.HARBOR_HALF_Z)
	else:
		target_world = _pick_target(district, current_pos)
		_goals_in_district += 1
		if _goals_in_district >= GOALS_PER_DISTRICT:
			_goals_in_district = 0
			_district_turn += 1
	target_world.y = current_pos.y
	target_district = String(CityConfig.NEIGHBORHOODS[district])


## Va por las calles: sale a la más cercana, sigue hasta la columna del destino y
## luego recto hacia él. Apunta poco más adelante para no cortar por los edificios.
func _waypoint(pos: Vector3) -> Vector3:
	if approach.is_finite():
		return approach
	var cross := snap_to_crossing(pos)
	var off_x := absf(pos.x - cross.x)
	var off_z := absf(pos.z - cross.z)
	if absf(target_world.x - pos.x) <= LANE_M:
		return Vector3(target_world.x, pos.y,
			move_toward(pos.z, target_world.z, LOOK_AHEAD_M))
	if off_z <= LANE_M:
		return Vector3(move_toward(pos.x, target_world.x, LOOK_AHEAD_M), pos.y, cross.z)
	if off_x <= LANE_M:
		return Vector3(cross.x, pos.y, cross.z)
	if off_z < off_x:
		return Vector3(pos.x, pos.y, cross.z)
	return Vector3(cross.x, pos.y, pos.z)


## Al volante levanta el pie en recta y frena antes de girar.
func _apply_speed(out_buf: PackedFloat32Array, steer: float) -> void:
	if not driving:
		# Con el rumbo muy desviado se para en vez de alejarse en círculos.
		out_buf[IntentIdx.THROTTLE] = 0.85 if absf(steer) < 0.95 else 0.0
		return
	var limit := CRUISE_SPEED if absf(steer) < 0.5 else TURN_SPEED
	out_buf[IntentIdx.THROTTLE] = 0.85 if speed < limit else 0.0
	out_buf[IntentIdx.BRAKE] = 1.0 if speed > limit + 3.0 else 0.0


func _compute_steer(point: Vector3, actor_pos: Vector3, actor_yaw: float) -> float:
	var desired_yaw := atan2(actor_pos.x - point.x, actor_pos.z - point.z)
	return clampf(wrapf(desired_yaw - actor_yaw, -PI, PI) * 1.45, -1.0, 1.0)


func _apply_goal_modifiers(out_buf: PackedFloat32Array, dt: float) -> void:
	match current_goal:
		Goal.PROVOKE_AND_COVER:
			if driving:
				out_buf[IntentIdx.INTERACT] = _pulse(3.0)
				return
			out_buf[IntentIdx.COVER] = 1.0 if goal_elapsed_s > 6.0 else 0.0
			out_buf[IntentIdx.FIRE] = 1.0 if fmod(goal_elapsed_s, 2.5) < 0.35 else 0.0
		Goal.PERSISTENCE_ROUNDTRIP:
			out_buf[IntentIdx.SAVE_PULSE] = 1.0 if _save_pending else 0.0
			_save_pending = false
		Goal.CHAOS_FUZZ:
			_apply_fuzz(out_buf, dt)


func _pulse(period_s: float) -> float:
	return 1.0 if fmod(goal_elapsed_s, period_s) < 0.25 else 0.0


func _apply_fuzz(out_buf: PackedFloat32Array, dt: float) -> void:
	_fuzz_timer_s -= dt
	if _fuzz_timer_s <= 0.0:
		_fuzz_timer_s = rng.randf_range(0.6, 1.8)
		_fuzz_mode = rng.randi_range(0, 3)
	if _fuzz_mode == 1:
		out_buf[IntentIdx.HANDBRAKE] = 1.0
		out_buf[IntentIdx.STEER] = 1.0
	elif _fuzz_mode == 2:
		out_buf[IntentIdx.INTERACT] = _pulse(6.0)
	elif _fuzz_mode == 3:
		out_buf[IntentIdx.COVER] = 1.0


## Rellena out_buf. Devuelve true si en este paso ha cambiado de objetivo.
func step_intent(
	out_buf: PackedFloat32Array,
	actor_pos: Vector3,
	actor_yaw: float,
	delta: float
) -> bool:
	if out_buf.size() < INTENT_BUFFER_SIZE:
		return false
	out_buf.fill(0.0)
	var dt := clampf(sanitize_float(delta, 0.016), 0.0, 0.25)
	var pos := actor_pos if actor_pos.is_finite() else Vector3.ZERO
	goal_elapsed_s += dt
	var dist := Vector2(target_world.x - pos.x, target_world.z - pos.z).length()
	var arrived := dist <= ARRIVAL_RADIUS_M and not approach.is_finite()
	if arrived or goal_elapsed_s >= GOAL_MAX_DURATION_S:
		select_next_goal(pos)
		return true
	if _escape(out_buf, dt):
		return false
	var point := _waypoint(pos)
	var steer := _compute_steer(point, pos, sanitize_float(actor_yaw, 0.0))
	out_buf[IntentIdx.STEER] = steer
	_apply_speed(out_buf, steer)
	if approach.is_finite() and Vector2(point.x - pos.x, point.z - pos.z).length() < BOARD_RADIUS_M:
		out_buf[IntentIdx.THROTTLE] = 0.0
		out_buf[IntentIdx.INTERACT] = _pulse(1.5)
	_apply_goal_modifiers(out_buf, dt)
	_watch_blocked(out_buf, pos, dt)
	return false


func _watch_blocked(out_buf: PackedFloat32Array, pos: Vector3, dt: float) -> void:
	var pushing := out_buf[IntentIdx.THROTTLE] > 0.1 and speed < BLOCKED_SPEED
	_blocked_s = _blocked_s + dt if pushing else 0.0
	if _blocked_s >= BLOCKED_S:
		_blocks = _blocks + 1 if pos.distance_to(_blocked_at) < SAME_SPOT_M else 1
		_blocked_at = pos
		back_off()
		if driving and _blocks >= MAX_BLOCKS:
			_blocks = 0
			out_buf[IntentIdx.INTERACT] = 1.0


func _escape(out_buf: PackedFloat32Array, dt: float) -> bool:
	if _backoff_s > 0.0:
		_backoff_s -= dt
		out_buf[IntentIdx.BRAKE] = 1.0
		out_buf[IntentIdx.STEER] = _backoff_side
		return true
	if _detour_s > 0.0:
		_detour_s -= dt
		out_buf[IntentIdx.THROTTLE] = 0.85
		return true
	return false
