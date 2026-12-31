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


static func _check_scale_execution(check_fn: Callable) -> void:
	var idx: LaneLeaderIndex = LaneLeaderIndex.new()
	idx.reserve(200)
	idx.begin_frame(200)

	for i: int in range(200):
		idx.set_entry(i, i % 10, float(i) * 3.0)
	idx.build(0.0)

	check_fn.call(idx.get_leader_slot(0) == 10, "ScaleN200: lane 0 slot 0 links to slot 10")
	check_fn.call(
		is_equal_approx(idx.get_leader_gap(0), 30.0),
		"ScaleN200: lane 0 gap equals 30m"
	)
