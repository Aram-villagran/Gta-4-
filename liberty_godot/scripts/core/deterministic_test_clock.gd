class_name DeterministicTestClock
extends RefCounted

## Frame-stepped deterministic condition poller backed by AsyncConditionWaiter.
## Eliminates wall-clock create_timer flakiness under varying CPU load (Audit Eje E #E3).

var _waiter: AsyncConditionWaiter = AsyncConditionWaiter.new(5.0, 2)
var _last_settled_frame: int = -1
var _last_elapsed_sec: float = 0.0


func poll_until(
	condition_fn: Callable,
	fixed_delta: float = 0.0166667,
	max_frames: int = 300,
	stable_frames: int = 3
) -> bool:
	var dt: float = maxf(0.001, fixed_delta)
	var limit: int = maxi(1, max_frames)
	var budget_sec: float = dt * float(limit) + dt * 0.5
	_waiter.reset(budget_sec, stable_frames)
	_last_settled_frame = -1
	_last_elapsed_sec = 0.0

	for frame_idx: int in range(limit):
		var ok: bool = bool(condition_fn.call())
		var status: int = _waiter.poll(dt, ok)
		if status == AsyncConditionWaiter.Status.SATISFIED:
			_last_settled_frame = frame_idx + 1
			_last_elapsed_sec = _waiter.get_elapsed()
			return true
		if status == AsyncConditionWaiter.Status.TIMED_OUT:
			break

	_last_elapsed_sec = _waiter.get_elapsed()
	return false


func get_last_settled_frame() -> int:
	return _last_settled_frame


func get_last_elapsed_sec() -> float:
	return _last_elapsed_sec
