class_name Slice12ReliabilityChecks
extends Node

## Deterministic verification suite (16 checks) for Slice 12 reliability:
## 1) O(N log N) Comb-Sorted LaneLeaderIndex at N=200 (Audit Eje D)
## 2) AsyncConditionWaiter stability & timeout behavior (Audit Eje E #E3)
## 3) VehicleInputFuzzer & invariant checks (Audit Eje I #I3)
## 4) SoakLeakProbe node-count delta verification (Audit Eje C #C5)
## Adapter slice: advance() runs the suite with the smoke check callable.

var _check_cb: Callable = Callable()
var _started: bool = false
var _done: bool = false


func bind(_tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_check_cb = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check_cb.is_null():
		return
	_started = true
	Slice12ReliabilityChecks.run_with_check(_check_cb)
	_done = true


static func run_with_check(check_fn: Callable) -> void:
	_check_comb_sorted_lane_index(check_fn)
	_check_async_condition_waiter(check_fn)
	_check_vehicle_input_fuzzer(check_fn)
	_check_soak_leak_probe(check_fn)


static func _check_comb_sorted_lane_index(check_fn: Callable) -> void:
	var idx: LaneLeaderIndex = LaneLeaderIndex.new()
	idx.reserve(200)
	idx.begin_frame(200)
	for i: int in range(200):
		var rev_slot: int = 199 - i
		idx.set_entry(rev_slot, i % 8, float(i) * 4.0)
	idx.build(0.0)

	check_fn.call(idx.get_leader_slot(199) == 191, "CombLaneIndex: reverse-inserted slot 199 -> leader 191")
	check_fn.call(is_equal_approx(idx.get_leader_gap(199), 32.0), "CombLaneIndex: lane 0 gap equals 32m")
	check_fn.call(idx.get_leader_slot(0) == LaneLeaderIndex.INVALID_INDEX, "CombLaneIndex: front slot clear")
	check_fn.call(idx.get_leader_slot(198) == 190, "CombLaneIndex: lane 1 slot 198 -> leader 190")


static func _check_async_condition_waiter(check_fn: Callable) -> void:
	var waiter: AsyncConditionWaiter = AsyncConditionWaiter.new(1.0, 3)
	check_fn.call(waiter.poll(0.1, true) == AsyncConditionWaiter.Status.PENDING, "Waiter: step 1/3 stays pending")
	check_fn.call(waiter.poll(0.1, false) == AsyncConditionWaiter.Status.PENDING, "Waiter: blip resets streak")
	waiter.poll(0.1, true)
	waiter.poll(0.1, true)
	var done_status: int = waiter.poll(0.1, true)
	check_fn.call(
		done_status == AsyncConditionWaiter.Status.SATISFIED and waiter.is_satisfied(),
		"Waiter: satisfies after 3 consecutive true polls"
	)
	waiter.reset(0.5, 1)
	var timeout_status: int = waiter.poll(0.6, false)
	check_fn.call(
		timeout_status == AsyncConditionWaiter.Status.TIMED_OUT and waiter.is_done(),
		"Waiter: transitions to TIMED_OUT when budget expires"
	)


static func _check_vehicle_input_fuzzer(check_fn: Callable) -> void:
	var fuzzer: VehicleInputFuzzer = VehicleInputFuzzer.new(42)
	var all_in_range: bool = true
	for step_idx: int in range(50):
		var inp: Dictionary = fuzzer.next_step_inputs()
		var thr: float = float(inp["throttle"])
		var str_val: float = float(inp["steer"])
		if thr < 0.0 or thr > 1.0 or str_val < -1.0 or str_val > 1.0:
			all_in_range = false
	check_fn.call(all_in_range, "Fuzzer: 50 generated steps stay within normalized bounds")
	check_fn.call(
		VehicleInputFuzzer.check_vehicle_invariants(Vector3.ZERO, Vector3(20.0, 0.0, 0.0), 1.85),
		"Fuzzer: valid physical state passes invariant check"
	)
	check_fn.call(
		not VehicleInputFuzzer.check_vehicle_invariants(Vector3(NAN, 0.0, 0.0), Vector3.ZERO, 1.85),
		"Fuzzer: rejects NaN position"
	)
	check_fn.call(
		not VehicleInputFuzzer.check_vehicle_invariants(Vector3.ZERO, Vector3(150.0, 0.0, 0.0), 1.85),
		"Fuzzer: rejects unphysical overspeed"
	)


static func _check_soak_leak_probe(check_fn: Callable) -> void:
	var probe: SoakLeakProbe = SoakLeakProbe.new()
	probe.capture_baseline()
	var temp_nodes: Array[Node] = []
	for i: int in range(5):
		temp_nodes.append(Node.new())
	# OBJECT_NODE_COUNT only refreshes per frame, so the synchronous growth
	# assertion uses the live OBJECT_COUNT delta of the orphan nodes.
	var grown: Dictionary = probe.evaluate_delta(2)
	check_fn.call(
		int(grown["object_delta"]) == 5 and int(grown["object_delta"]) > 2,
		"SoakProbe: detects +5 orphan node growth over budget"
	)
	for n: Node in temp_nodes:
		n.free()
	var restored: Dictionary = probe.evaluate_delta(0)
	check_fn.call(
		int(restored["object_delta"]) == 0,
		"SoakProbe: confirms zero node leak after cleanup"
	)
