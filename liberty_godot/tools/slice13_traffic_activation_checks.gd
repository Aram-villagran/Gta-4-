extends Node

## Deterministic verification suite (16 checks) for Slice 13B active traffic LOD & preemption:
## 1) TrafficLodActuator cadence & accounting across FULL/INTERVAL/DATA (8 checks)
## 2) EmergencyPreemptionCoordinator corridor detection, ALL_RED_CLEARANCE & release (8 checks)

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
	_check_lod_cadence(check_fn)
	_check_lod_node_application(check_fn)
	_check_emergency_preemption_trigger(check_fn)
	_check_emergency_preemption_release(check_fn)


static func _check_lod_cadence(check_fn: Callable) -> void:
	var act: TrafficLodActuator = TrafficLodActuator.new()
	check_fn.call(
		act.should_step_tier(TrafficLodTierSolver.Tier.FULL, 1, 0)
		and act.should_step_tier(TrafficLodTierSolver.Tier.FULL, 2, 0),
		"LodActuator: FULL tier steps every single tick"
	)
	check_fn.call(
		act.should_step_tier(TrafficLodTierSolver.Tier.SIMPLIFIED, 3, 1),
		"LodActuator: SIMPLIFIED tier steps every tick"
	)
	check_fn.call(
		act.should_step_tier(TrafficLodTierSolver.Tier.INTERVAL, 4, 0)
		and not act.should_step_tier(TrafficLodTierSolver.Tier.INTERVAL, 5, 0),
		"LodActuator: INTERVAL tier throttles to 1 in 4 ticks"
	)
	check_fn.call(
		act.should_step_tier(TrafficLodTierSolver.Tier.DATA, 12, 0)
		and not act.should_step_tier(TrafficLodTierSolver.Tier.DATA, 13, 0),
		"LodActuator: DATA tier throttles to 1 in 12 ticks"
	)


static func _check_lod_node_application(check_fn: Callable) -> void:
	var act: TrafficLodActuator = TrafficLodActuator.new()
	var car: Node3D = Node3D.new()
	act.begin_tick()

	var was_visible: bool = car.visible
	var was_physics: bool = car.is_physics_processing()
	var s_data: bool = act.apply_to_vehicle(car, TrafficLodTierSolver.Tier.DATA, 1, 0)
	check_fn.call(not s_data, "LodActuator: DATA skips the off-cadence tick")
	check_fn.call(
		car.visible == was_visible and car.is_physics_processing() == was_physics,
		"LodActuator: no toca visible ni physics_process (dueño único: SimDirector)"
	)

	var s_full: bool = act.apply_to_vehicle(car, TrafficLodTierSolver.Tier.FULL, 1, 0)
	check_fn.call(s_full, "LodActuator: FULL entra siempre en el tick")
	check_fn.call(
		act.get_stepped_count() == 1 and act.get_throttled_count() == 1,
		"LodActuator: tracks stepped vs throttled budgets accurately"
	)
	car.free()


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
