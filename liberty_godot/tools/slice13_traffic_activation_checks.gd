extends Node

## Deterministic verification suite (8 checks) for Slice 13B preemption:
## EmergencyPreemptionCoordinator corridor detection, ALL_RED_CLEARANCE & release (8 checks)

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
	_check_emergency_preemption_trigger(check_fn)
	_check_emergency_preemption_release(check_fn)


static func _check_emergency_preemption_trigger(check_fn: Callable) -> void:
	var coord: EmergencyPreemptionCoordinator = EmergencyPreemptionCoordinator.new(65.0)
	var reg: IntersectionApproachRegistry = IntersectionApproachRegistry.new(1.5)
	var int_pos: Vector3 = Vector3(100.0, 0.0, 100.0)
	var positions: Array[Vector3] = [Vector3(60.0, 0.0, 100.0)]
	var forwards: Array[Vector3] = [Vector3(1.0, 0.0, 0.0)]

	var p1: int = coord.update_intersection(reg, int_pos, positions, forwards, 0.5)
	check_fn.call(
		p1 == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE,
		"PreemptCoord: approaching EW emergency triggers ALL_RED_CLEARANCE"
	)
	check_fn.call(
		not reg.is_axis_green(IntersectionApproachRegistry.Axis.NORTH_SOUTH)
		and not reg.is_axis_green(IntersectionApproachRegistry.Axis.EAST_WEST),
		"PreemptCoord: blocks cross traffic during clearance"
	)
	var p2: int = coord.update_intersection(reg, int_pos, positions, forwards, 1.1)
	check_fn.call(
		p2 == IntersectionApproachRegistry.SignalPhase.EW_GREEN,
		"PreemptCoord: grants EW_GREEN after 1.5s clearance"
	)
	check_fn.call(
		coord.classify_axis(Vector3(0.0, 0.0, -1.0)) == IntersectionApproachRegistry.Axis.NORTH_SOUTH,
		"PreemptCoord: classifies Z-aligned vector as NORTH_SOUTH"
	)


static func _check_emergency_preemption_release(check_fn: Callable) -> void:
	var coord: EmergencyPreemptionCoordinator = EmergencyPreemptionCoordinator.new(65.0)
	var reg: IntersectionApproachRegistry = IntersectionApproachRegistry.new(1.0)
	var int_pos: Vector3 = Vector3.ZERO
	var far_pos: Array[Vector3] = [Vector3(120.0, 0.0, 0.0)]
	var forwards: Array[Vector3] = [Vector3(-1.0, 0.0, 0.0)]

	var phase_far: int = coord.update_intersection(reg, int_pos, far_pos, forwards, 0.1)
	check_fn.call(
		phase_far == IntersectionApproachRegistry.SignalPhase.NS_GREEN,
		"PreemptCoord: ignores emergency vehicle outside 65m radius"
	)

	var receding_pos: Array[Vector3] = [Vector3(20.0, 0.0, 0.0)]
	var receding_fwd: Array[Vector3] = [Vector3(1.0, 0.0, 0.0)]
	var phase_recede: int = coord.update_intersection(
		reg, int_pos, receding_pos, receding_fwd, 0.1
	)
	check_fn.call(
		phase_recede == IntersectionApproachRegistry.SignalPhase.NS_GREEN,
		"PreemptCoord: ignores receding emergency vehicle moving away"
	)
	check_fn.call(
		reg.is_axis_green(IntersectionApproachRegistry.Axis.NORTH_SOUTH),
		"PreemptCoord: keeps normal NS_GREEN when no corridor request active"
	)
	check_fn.call(
		coord.classify_axis(Vector3(-1.0, 0.0, 0.0)) == IntersectionApproachRegistry.Axis.EAST_WEST,
		"PreemptCoord: classifies X-aligned vector as EAST_WEST"
	)
