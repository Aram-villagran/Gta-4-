class_name EmergencyPreemptionCoordinator
extends RefCounted

## Bridges approaching emergency vehicles (sirens active) to IntersectionApproachRegistry,
## triggering mandatory ALL_RED_CLEARANCE before granting corridor green (P3.4 / Anexo B #3).

const DEFAULT_PREEMPT_RADIUS_M: float = 65.0
const MIN_APPROACH_ALIGNMENT: float = 0.35

var _preempt_radius_sq: float = DEFAULT_PREEMPT_RADIUS_M * DEFAULT_PREEMPT_RADIUS_M


func _init(preempt_radius_m: float = DEFAULT_PREEMPT_RADIUS_M) -> void:
	var r: float = maxf(10.0, preempt_radius_m)
	_preempt_radius_sq = r * r


func update_intersection(
	registry: IntersectionApproachRegistry,
	intersection_pos: Vector3,
	emergency_positions: Array[Vector3],
	emergency_forwards: Array[Vector3],
	delta: float
) -> int:
	if registry == null:
		return IntersectionApproachRegistry.SignalPhase.NS_GREEN
	var chosen_axis: int = _find_priority_axis(
		intersection_pos, emergency_positions, emergency_forwards
	)
	if chosen_axis >= 0:
		registry.request_preemption(chosen_axis)
	else:
		registry.clear_preemption()
	return registry.step(delta)


func classify_axis(forward_vec: Vector3) -> int:
	if absf(forward_vec.x) > absf(forward_vec.z):
		return IntersectionApproachRegistry.Axis.EAST_WEST
	return IntersectionApproachRegistry.Axis.NORTH_SOUTH


func _find_priority_axis(
	intersection_pos: Vector3,
	positions: Array[Vector3],
	forwards: Array[Vector3]
) -> int:
	var count: int = mini(positions.size(), forwards.size())
	var best_dist_sq: float = _preempt_radius_sq + 1.0
	var best_axis: int = -1
	for i: int in range(count):
		var to_int: Vector3 = intersection_pos - positions[i]
		to_int.y = 0.0
		var dist_sq: float = to_int.length_squared()
		if dist_sq > _preempt_radius_sq or dist_sq >= best_dist_sq:
			continue
		var dir_to_int: Vector3 = to_int.normalized() if dist_sq > 0.001 else forwards[i]
		var fwd_flat: Vector3 = Vector3(forwards[i].x, 0.0, forwards[i].z).normalized()
		if fwd_flat.dot(dir_to_int) >= MIN_APPROACH_ALIGNMENT:
			best_dist_sq = dist_sq
			best_axis = classify_axis(fwd_flat)
	return best_axis
