class_name WitnessCallState
extends RefCounted

## Atomic state machine for pedestrian witness crime reporting.
## Guarantees failed dispatch attempts clear accumulated load and stale
## coordinates so ghost calls never trigger in old districts (Anexo B #6).

var _loads: float = 0.0
var _call_position: Vector3 = Vector3.ZERO
var _has_pending_call: bool = false
var _cooldown_remaining: float = 0.0


func tick_cooldown(delta: float) -> void:
	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(0.0, _cooldown_remaining - maxf(0.0, delta))


func can_report() -> bool:
	return _cooldown_remaining <= 0.0


func accumulate_crime(crime_pos: Vector3, load_delta: float, threshold: float) -> bool:
	if not can_report() or load_delta <= 0.0:
		return false
	_loads += load_delta
	_call_position = crime_pos
	if _loads >= maxf(0.01, threshold):
		_has_pending_call = true
		return true
	return false


func finalize_dispatch(dispatch_succeeded: bool, cooldown_sec: float) -> Vector3:
	var dispatched_pos: Vector3 = _call_position
	reset_pending_report()
	if dispatch_succeeded:
		_cooldown_remaining = maxf(0.0, cooldown_sec)
		return dispatched_pos
	return Vector3.ZERO


func reset_pending_report() -> void:
	_loads = 0.0
	_call_position = Vector3.ZERO
	_has_pending_call = false


func get_load() -> float:
	return _loads


func get_call_position() -> Vector3:
	return _call_position


func has_pending_call() -> bool:
	return _has_pending_call
