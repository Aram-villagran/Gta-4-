class_name AsyncConditionWaiter
extends RefCounted

## Deterministic condition-based waiter with bounded timeout and consecutive
## stability frames. Replaces fragile fixed create_timer waits (Audit Eje E #E3).

enum Status {
	PENDING = 0,
	SATISFIED = 1,
	TIMED_OUT = 2,
}

var _timeout_sec: float = 5.0
var _required_stable_steps: int = 1
var _elapsed_sec: float = 0.0
var _consecutive_hits: int = 0
var _status: int = Status.PENDING


func _init(timeout_sec: float = 5.0, required_stable_steps: int = 1) -> void:
	reset(timeout_sec, required_stable_steps)


func reset(timeout_sec: float = 5.0, required_stable_steps: int = 1) -> void:
	_timeout_sec = maxf(0.01, timeout_sec)
	_required_stable_steps = maxi(1, required_stable_steps)
	_elapsed_sec = 0.0
	_consecutive_hits = 0
	_status = Status.PENDING


func poll(delta: float, condition_met: bool) -> int:
	if _status != Status.PENDING:
		return _status
	_elapsed_sec += maxf(0.0, delta)
	if condition_met:
		_consecutive_hits += 1
		if _consecutive_hits >= _required_stable_steps:
			_status = Status.SATISFIED
			return _status
	else:
		_consecutive_hits = 0
	if _elapsed_sec >= _timeout_sec:
		_status = Status.TIMED_OUT
	return _status


func is_done() -> bool:
	return _status != Status.PENDING


func is_satisfied() -> bool:
	return _status == Status.SATISFIED


func get_elapsed() -> float:
	return _elapsed_sec
