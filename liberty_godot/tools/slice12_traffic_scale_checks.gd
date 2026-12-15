class_name Slice12TrafficScaleChecks
extends Node

## Deterministic verification suite (16 checks) for Slice 12 traffic scaling:
## 1) IntersectionApproachRegistry preemption & all-red clearance (Anexo B #3)
## 2) TrafficLodTierSolver hysteresis & budget caps (P3.5)
## 3) Combined N=200 scale execution budget (Audit Eje D)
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
	Slice12TrafficScaleChecks.run_with_check(_check_cb)
	_done = true


static func run_with_check(check_fn: Callable) -> void:
	_check_intersection_registration(check_fn)
	_check_intersection_preemption(check_fn)
	_check_traffic_lod_solver(check_fn)
	_check_scale_execution(check_fn)


static func _check_intersection_registration(check_fn: Callable) -> void:
	var reg: IntersectionApproachRegistry = IntersectionApproachRegistry.new(1.5)
	reg.begin_tick()
	check_fn.call(
		reg.register_approach(101, IntersectionApproachRegistry.Axis.NORTH_SOUTH),
		"IntersectionReg: registers NS vehicle"
	)
	check_fn.call(
		reg.register_approach(202, IntersectionApproachRegistry.Axis.EAST_WEST),
		"IntersectionReg: registers EW vehicle"
	)
	check_fn.call(
		reg.approach_count(IntersectionApproachRegistry.Axis.NORTH_SOUTH) == 1
		and reg.approach_count(IntersectionApproachRegistry.Axis.EAST_WEST) == 1,
		"IntersectionReg: tracks per-axis counts accurately"
	)


static func _check_intersection_preemption(check_fn: Callable) -> void:
	var reg: IntersectionApproachRegistry = IntersectionApproachRegistry.new(1.5)
	reg.request_preemption(IntersectionApproachRegistry.Axis.EAST_WEST)
	check_fn.call(
		reg.get_phase() == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE,
		"IntersectionReg: enters ALL_RED_CLEARANCE before switching axis"
	)
	check_fn.call(
		not reg.is_axis_green(IntersectionApproachRegistry.Axis.NORTH_SOUTH)
		and not reg.is_axis_green(IntersectionApproachRegistry.Axis.EAST_WEST),
		"IntersectionReg: neither axis green during clearance"
	)
	reg.step(0.8)
	check_fn.call(
		reg.get_phase() == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE,
		"IntersectionReg: holds clearance until timer elapses"
	)
	reg.step(0.8)
	check_fn.call(
		reg.is_axis_green(IntersectionApproachRegistry.Axis.EAST_WEST),
		"IntersectionReg: grants EW green after clearance completes"
	)


static func _check_traffic_lod_solver(check_fn: Callable) -> void:
	var lod: TrafficLodTierSolver = TrafficLodTierSolver.new()
	lod.begin_frame(40, 60)

	var t_enter: int = lod.evaluate_tier(54.0, TrafficLodTierSolver.Tier.SIMPLIFIED)
	check_fn.call(t_enter == TrafficLodTierSolver.Tier.FULL, "LodSolver: enters FULL at 54m")

	var t_hyst: int = lod.evaluate_tier(59.0, TrafficLodTierSolver.Tier.FULL)
	check_fn.call(
		t_hyst == TrafficLodTierSolver.Tier.FULL,
		"LodSolver: hysteresis keeps FULL at 59m (< 62m exit)"
	)

	var t_exit: int = lod.evaluate_tier(63.0, TrafficLodTierSolver.Tier.FULL)
	check_fn.call(
		t_exit == TrafficLodTierSolver.Tier.SIMPLIFIED,
		"LodSolver: exits FULL to SIMPLIFIED at 63m"
	)

	var t_far: int = lod.evaluate_tier(270.0, TrafficLodTierSolver.Tier.INTERVAL)
	check_fn.call(t_far == TrafficLodTierSolver.Tier.DATA, "LodSolver: assigns DATA beyond 255m")

	lod.begin_frame(2, 1)
	lod.evaluate_tier(10.0, TrafficLodTierSolver.Tier.FULL)
	lod.evaluate_tier(12.0, TrafficLodTierSolver.Tier.FULL)
	var capped_tier: int = lod.evaluate_tier(14.0, TrafficLodTierSolver.Tier.FULL)
	check_fn.call(
		capped_tier == TrafficLodTierSolver.Tier.SIMPLIFIED and lod.get_used_full() == 2,
		"LodSolver: enforces hard FULL budget cap (2)"
	)


static func _check_scale_execution(check_fn: Callable) -> void:
	var idx: LaneLeaderIndex = LaneLeaderIndex.new()
	var lod: TrafficLodTierSolver = TrafficLodTierSolver.new()
	idx.reserve(200)
	idx.begin_frame(200)
	lod.begin_frame(40, 60)

	for i: int in range(200):
		idx.set_entry(i, i % 10, float(i) * 3.0)
		var dist: float = 10.0 if i < 80 else (100.0 if i < 160 else 300.0)
		lod.evaluate_tier(dist, TrafficLodTierSolver.Tier.DATA)
	idx.build(0.0)

	check_fn.call(lod.get_used_full() == 40, "ScaleN200: caps FULL vehicles at 40")
	check_fn.call(lod.get_used_simplified() == 60, "ScaleN200: caps SIMPLIFIED vehicles at 60")
	check_fn.call(idx.get_leader_slot(0) == 10, "ScaleN200: lane 0 slot 0 links to slot 10")
	check_fn.call(
		is_equal_approx(idx.get_leader_gap(0), 30.0),
		"ScaleN200: lane 0 gap equals 30m"
	)
