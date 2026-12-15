class_name VehicleInvariantProbe
extends RefCounted

## Runs a deterministic N-step adversarial input fuzz simulation (default 500 steps)
## verifying physical invariants, bounded velocity and grip stability (Audit Eje I #I3).

const BASE_REAR_GRIP: float = 1.85
const HANDBRAKE_GRIP: float = 1.02
const MAX_ACCEL_MPS2: float = 14.0
const MAX_BRAKE_MPS2: float = 22.0
const DRAG_COEFF: float = 0.012
const FIXED_DT: float = 0.0166667


func run_fuzz_session(seed_value: int = 2026, step_count: int = 500) -> Dictionary:
	var fuzzer: VehicleInputFuzzer = VehicleInputFuzzer.new(seed_value)
	var state: Dictionary = {
		"pos": Vector3.ZERO,
		"vel": Vector3.ZERO,
		"yaw": 0.0,
		"rear_grip": BASE_REAR_GRIP,
		"max_speed": 0.0,
		"violations": 0,
	}
	for step_idx: int in range(maxi(1, step_count)):
		_advance_fuzz_step(fuzzer.next_step_inputs(), state)

	return {
		"seed": seed_value,
		"steps": step_count,
		"violations": int(state["violations"]),
		"max_speed_mps": snappedf(float(state["max_speed"]), 0.01),
		"final_pos": state["pos"],
		"final_rear_grip": float(state["rear_grip"]),
	}


func _advance_fuzz_step(inp: Dictionary, state: Dictionary) -> void:
	var throttle: float = float(inp["throttle"])
	var brake: float = float(inp["brake"])
	var steer: float = float(inp["steer"])
	var handbrake: bool = bool(inp["handbrake"])

	var rear_grip: float = HANDBRAKE_GRIP if handbrake else BASE_REAR_GRIP
	var yaw: float = float(state["yaw"]) + steer * 1.8 * FIXED_DT
	var forward: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	var accel: float = (throttle * MAX_ACCEL_MPS2) - (brake * MAX_BRAKE_MPS2)
	var vel: Vector3 = Vector3(state["vel"]) + forward * (accel * FIXED_DT)
	vel *= maxf(0.0, 1.0 - DRAG_COEFF * FIXED_DT)
	var pos: Vector3 = Vector3(state["pos"]) + vel * FIXED_DT

	state["yaw"] = yaw
	state["vel"] = vel
	state["pos"] = pos
	state["rear_grip"] = rear_grip
	state["max_speed"] = maxf(float(state["max_speed"]), vel.length())
	if not VehicleInputFuzzer.check_vehicle_invariants(pos, vel, rear_grip):
		state["violations"] = int(state["violations"]) + 1
