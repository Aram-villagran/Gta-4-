extends Node

## Deterministic verification suite (16 checks) for Slice 12 anti-flake & fuzzing:
## 1) DeterministicTestClock frame-stepped polling (4 checks)
## 2) RagdollSettleGuard physical rest & freed-bone safety (4 checks)
## 3) VehicleInvariantProbe 500-step adversarial fuzzing & determinism (8 checks)

var _check_cb: Callable = Callable()
var _done: bool = false


func bind(_tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_check_cb = check_cb
	_done = false


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	if _check_cb.is_valid():
		run_with_check(_check_cb)


func finished() -> bool:
	return _done


static func run_with_check(check_fn: Callable) -> void:
	_check_deterministic_clock(check_fn)
	_check_ragdoll_settle_guard(check_fn)
	_check_vehicle_fuzz_invariants(check_fn)
	_check_vehicle_fuzz_determinism(check_fn)


static func _check_deterministic_clock(check_fn: Callable) -> void:
	var clock: DeterministicTestClock = DeterministicTestClock.new()
	var counter: Array[int] = [0]
	var cond_ok: Callable = func() -> bool:
		counter[0] += 1
		return counter[0] >= 5
	check_fn.call(clock.poll_until(cond_ok, 0.0166667, 30, 3), "TestClock: settles after 3 streak frames")
	check_fn.call(clock.get_last_settled_frame() == 7, "TestClock: settles on exact frame 7")
	var never_true: Callable = func() -> bool:
		return false
	check_fn.call(not clock.poll_until(never_true, 0.0166667, 10, 2), "TestClock: fails on timeout")
	check_fn.call(clock.get_last_settled_frame() == -1, "TestClock: reports -1 settled frame on timeout")


static func _check_ragdoll_settle_guard(check_fn: Callable) -> void:
	var guard: RagdollSettleGuard = RagdollSettleGuard.new(1.0, 3, 0.15, 0.20)
	var bone_a: RigidBody3D = RigidBody3D.new()
	var bone_b: RigidBody3D = RigidBody3D.new()
	bone_a.linear_velocity = Vector3(1.2, 0.0, 0.0)
	var bones: Array = [bone_a, bone_b]
	var s1: int = guard.step_bodies(0.05, bones)
	check_fn.call(s1 == AsyncConditionWaiter.Status.PENDING and not guard.is_settled(), "RagdollGuard: pending while moving")
	bone_a.linear_velocity = Vector3(0.04, 0.0, 0.0)
	guard.step_bodies(0.05, bones)
	guard.step_bodies(0.05, bones)
	var s_done: int = guard.step_bodies(0.05, bones)
	check_fn.call(s_done == AsyncConditionWaiter.Status.SATISFIED and guard.is_settled(), "RagdollGuard: settles after 3 calm frames")
	bone_b.queue_free()
	check_fn.call(guard.are_bodies_calm(bones), "RagdollGuard: ignores queued_for_deletion bone")
	bone_a.queue_free()
	check_fn.call(not guard.are_bodies_calm(bones), "RagdollGuard: false when no live bodies remain")
	bone_a.free()
	bone_b.free()


static func _check_vehicle_fuzz_invariants(check_fn: Callable) -> void:
	var probe: VehicleInvariantProbe = VehicleInvariantProbe.new()
	var run_a: Dictionary = probe.run_fuzz_session(2026, 500)
	check_fn.call(int(run_a["violations"]) == 0, "Fuzz500: zero invariant violations across 500 steps")
	var peak: float = float(run_a["max_speed_mps"])
	check_fn.call(peak > 5.0 and peak <= 115.0, "Fuzz500: peak speed within realistic physical cap")
	var grip_a: float = float(run_a["final_rear_grip"])
	check_fn.call(is_equal_approx(grip_a, 1.85) or is_equal_approx(grip_a, 1.02), "Fuzz500: rear grip valid after handbrake pulses")
	check_fn.call(int(run_a["steps"]) == 500 and Vector3(run_a["final_pos"]).is_finite(), "Fuzz500: 500 steps finish finite")


static func _check_vehicle_fuzz_determinism(check_fn: Callable) -> void:
	var probe: VehicleInvariantProbe = VehicleInvariantProbe.new()
	var run_a: Dictionary = probe.run_fuzz_session(2026, 500)
	var run_b: Dictionary = probe.run_fuzz_session(2026, 500)
	var run_alt: Dictionary = probe.run_fuzz_session(9001, 500)
	check_fn.call(run_a["final_pos"] == run_b["final_pos"], "Fuzz500: identical seed gives bit-exact position")
	check_fn.call(is_equal_approx(float(run_a["max_speed_mps"]), float(run_b["max_speed_mps"])), "Fuzz500: identical peak speed")
	check_fn.call(int(run_alt["violations"]) == 0 and Vector3(run_alt["final_pos"]).is_finite(), "Fuzz500: seed 9001 passes 0 violations")
	check_fn.call(run_alt["final_pos"] != run_a["final_pos"], "Fuzz500: distinct seeds explore distinct trajectories")
