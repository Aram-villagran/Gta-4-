class_name Slice12ReliabilityChecks
extends Node

## Deterministic verification suite for Slice 12 reliability:
## 1) O(N log N) Comb-Sorted LaneLeaderIndex at N=200 (Audit Eje D)
## 2) AsyncConditionWaiter stability & timeout behavior (Audit Eje E #E3)
## 3) VehicleInputFuzzer & invariant checks (Audit Eje I #I3)
## 4) Headless FX execution & node cleanup (Explosion, TracerFX, ImpactFX)

const EXPLOSION_PATH := "res://scripts/combat/explosion.gd"
const TRACER_FX_PATH := "res://scripts/visual/tracer_fx.gd"
const IMPACT_FX_PATH := "res://scripts/visual/impact_fx.gd"

var _tree: SceneTree = null
var _check_cb: Callable = Callable()
var _started: bool = false
var _done: bool = false


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check_cb = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check_cb.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	run_with_check(_check_cb)
	await _check_fx_headless_cleanup(_tree, _check_cb)
	_done = true


static func run_with_check(check_fn: Callable) -> void:
	_check_comb_sorted_lane_index(check_fn)
	_check_async_condition_waiter(check_fn)
	_check_vehicle_input_fuzzer(check_fn)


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


static func _fx_clean(tree: SceneTree, fx_host: Node3D, tracer_script: GDScript) -> bool:
	var active: Array = tracer_script.get("_active")
	return fx_host.get_child_count() == 0 and tree.root.get_node_or_null("Explosion") == null and tree.root.get_node_or_null("Tracer") == null and active.is_empty()


static func _check_fx_headless_cleanup(tree: SceneTree, check_fn: Callable) -> void:
	if tree == null:
		check_fn.call(false, "FXHeadless: SceneTree disponible")
		return
	var explosion_script: GDScript = load(EXPLOSION_PATH)
	var tracer_script: GDScript = load(TRACER_FX_PATH)
	var impact_script: GDScript = load(IMPACT_FX_PATH)
	var fx_host := Node3D.new()
	fx_host.name = "FXTestHost"
	tree.root.add_child(fx_host)
	explosion_script.set("headless_test_mode", true)
	tracer_script.set("headless_test_mode", true)
	impact_script.set("headless_test_mode", true)
	explosion_script.call("spawn_effect", fx_host, Vector3(0.0, 2.0, 0.0), 6.0)
	tracer_script.call("spawn", tree, Vector3.ZERO, Vector3(0.0, 0.0, 12.0))
	impact_script.call("bullet_impact", fx_host, Vector3.ZERO, Vector3.UP)
	impact_script.call("sparks", fx_host, Vector3.ZERO, Vector3.UP)
	var tracer_active: Array = tracer_script.get("_active")
	check_fn.call(fx_host.get_child_count() == 3 and tree.root.get_node_or_null("Explosion") != null, "FXHeadless: Explosion.spawn_effect and ImpactFX emit real nodes in headless")
	check_fn.call(tree.root.get_node_or_null("Tracer") != null and tracer_active.size() >= 1, "FXHeadless: TracerFX spawns and tracks active tracer in headless")
	# Espera por condiciones reales (temporizadores de 2 s): sin asumir un plazo fijo.
	var waited := 0.0
	while waited < 4.0 and not _fx_clean(tree, fx_host, tracer_script):
		await tree.create_timer(0.2, false).timeout
		waited += 0.2
	check_fn.call(fx_host.get_child_count() == 0, "FXHeadless: ImpactFX frees all particle emitters after lifetime (%d left)" % fx_host.get_child_count())
	check_fn.call(_fx_clean(tree, fx_host, tracer_script), "FXHeadless: Explosion and TracerFX clean up all nodes with zero leaks")
	explosion_script.set("headless_test_mode", false)
	tracer_script.set("headless_test_mode", false)
	impact_script.set("headless_test_mode", false)
	fx_host.queue_free()
