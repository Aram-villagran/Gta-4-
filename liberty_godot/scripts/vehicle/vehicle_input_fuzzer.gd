class_name VehicleInputFuzzer
extends RefCounted

## Deterministic stateless-seed input fuzzer for vehicle physics validation.
## Generates adversarial throttle, brake, steer and handbrake sequences and
## checks physical invariants (no NaN/INF, bounded speed, valid grip) (Audit Eje I #I3).

const MAX_PHYSICAL_SPEED_MPS: float = 115.0
const MIN_VALID_GRIP: float = 0.15
const MAX_VALID_GRIP: float = 6.00

var _state: int = 1337


func _init(seed_value: int = 1337) -> void:
	_state = seed_value if seed_value != 0 else 1337


func next_step_inputs() -> Dictionary:
	var throttle: float = _next_unit_float()
	var brake: float = _next_unit_float() if _next_unit_float() > 0.65 else 0.0
	var steer: float = (_next_unit_float() * 2.0) - 1.0
	var handbrake: bool = _next_unit_float() > 0.82
	return {
		"throttle": throttle,
		"brake": brake,
		"steer": steer,
		"handbrake": handbrake,
	}


static func check_vehicle_invariants(
	position: Vector3,
	linear_velocity: Vector3,
	rear_grip: float
) -> bool:
	if not position.is_finite() or not linear_velocity.is_finite():
		return false
	if is_nan(rear_grip) or is_inf(rear_grip):
		return false
	if rear_grip < MIN_VALID_GRIP or rear_grip > MAX_VALID_GRIP:
		return false
	if linear_velocity.length() > MAX_PHYSICAL_SPEED_MPS:
		return false
	return true


func _next_unit_float() -> float:
	_state = int((_state * 1103515245 + 12345) & 0x7fffffff)
	return float(_state) / float(0x7fffffff)
