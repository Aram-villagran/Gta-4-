class_name IntersectionApproachRegistry
extends RefCounted

## O(1) per-intersection approach registry with mandatory all-red clearance
## during emergency vehicle preemption (Anexo B #3 and Audit Eje D).

enum SignalPhase {
	NS_GREEN = 0,
	NS_YELLOW = 1,
	ALL_RED_CLEARANCE = 2,
	EW_GREEN = 3,
	EW_YELLOW = 4,
}

enum Axis {
	NORTH_SOUTH = 0,
	EAST_WEST = 1,
}

const DEFAULT_CLEARANCE_SEC: float = 1.50
const MAX_APPROACH_SLOTS: int = 32

var _phase: int = SignalPhase.NS_GREEN
var _phase_timer: float = 0.0
var _clearance_duration: float = DEFAULT_CLEARANCE_SEC
var _preempt_active: bool = false
var _preempt_target_axis: int = Axis.NORTH_SOUTH
var _ns_count: int = 0
var _ew_count: int = 0
var _ns_ids: PackedInt32Array = PackedInt32Array()
var _ew_ids: PackedInt32Array = PackedInt32Array()


func _init(clearance_sec: float = DEFAULT_CLEARANCE_SEC) -> void:
	_clearance_duration = maxf(0.25, clearance_sec)
	_ns_ids.resize(MAX_APPROACH_SLOTS)
	_ew_ids.resize(MAX_APPROACH_SLOTS)


func begin_tick() -> void:
	_ns_count = 0
	_ew_count = 0


func register_approach(vehicle_id: int, axis: int) -> bool:
	if axis == Axis.NORTH_SOUTH:
		if _ns_count >= MAX_APPROACH_SLOTS:
			return false
		_ns_ids[_ns_count] = vehicle_id
		_ns_count += 1
		return true
	if _ew_count >= MAX_APPROACH_SLOTS:
		return false
	_ew_ids[_ew_count] = vehicle_id
	_ew_count += 1
	return true


func request_preemption(target_axis: int) -> void:
	_preempt_active = true
	_preempt_target_axis = target_axis
	if target_axis == Axis.NORTH_SOUTH and _phase == SignalPhase.NS_GREEN:
		return
	if target_axis == Axis.EAST_WEST and _phase == SignalPhase.EW_GREEN:
		return
	if _phase != SignalPhase.ALL_RED_CLEARANCE:
		_phase = SignalPhase.ALL_RED_CLEARANCE
		_phase_timer = _clearance_duration


func clear_preemption() -> void:
	_preempt_active = false


func is_preemption_active() -> bool:
	return _preempt_active


func step(delta: float) -> int:
	if _phase == SignalPhase.ALL_RED_CLEARANCE:
		_phase_timer = maxf(0.0, _phase_timer - maxf(0.0, delta))
		if _phase_timer <= 0.0:
			_phase = _resolve_post_clearance_phase()
	return _phase


func get_phase() -> int:
	return _phase


func is_axis_green(axis: int) -> bool:
	if axis == Axis.NORTH_SOUTH:
		return _phase == SignalPhase.NS_GREEN
	return _phase == SignalPhase.EW_GREEN


func approach_count(axis: int) -> int:
	return _ns_count if axis == Axis.NORTH_SOUTH else _ew_count


func _resolve_post_clearance_phase() -> int:
	if _preempt_active:
		if _preempt_target_axis == Axis.NORTH_SOUTH:
			return SignalPhase.NS_GREEN
		return SignalPhase.EW_GREEN
	return SignalPhase.NS_GREEN
