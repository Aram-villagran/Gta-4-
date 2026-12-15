class_name RagdollSettleGuard
extends RefCounted

## Evaluates RigidBody3D / PhysicalBone3D ragdoll nodes for true physical rest
## across consecutive stable frames instead of fragile fixed timers (Audit Eje E #E3).

const DEFAULT_LINEAR_REST_SQ: float = 0.0225
const DEFAULT_ANGULAR_REST_SQ: float = 0.0400

var _waiter: AsyncConditionWaiter = AsyncConditionWaiter.new(8.0, 4)
var _linear_rest_sq: float = DEFAULT_LINEAR_REST_SQ
var _angular_rest_sq: float = DEFAULT_ANGULAR_REST_SQ


func _init(
	timeout_sec: float = 8.0,
	required_stable_frames: int = 4,
	linear_rest_speed: float = 0.15,
	angular_rest_speed: float = 0.20
) -> void:
	_linear_rest_sq = linear_rest_speed * linear_rest_speed
	_angular_rest_sq = angular_rest_speed * angular_rest_speed
	_waiter.reset(timeout_sec, required_stable_frames)


func reset(timeout_sec: float = 8.0, required_stable_frames: int = 4) -> void:
	_waiter.reset(timeout_sec, required_stable_frames)


func step_bodies(delta: float, bodies: Array) -> int:
	var all_calm: bool = are_bodies_calm(bodies)
	return _waiter.poll(delta, all_calm)


func are_bodies_calm(bodies: Array) -> bool:
	var valid_count: int = 0
	for item: Variant in bodies:
		if not (item is Node):
			continue
		var node: Node = item as Node
		if not NodeHealthGuard.is_alive(node):
			continue
		valid_count += 1
		if not _is_single_body_calm(node):
			return false
	return valid_count > 0


func is_settled() -> bool:
	return _waiter.is_satisfied()


func is_timed_out() -> bool:
	return _waiter.is_done() and not _waiter.is_satisfied()


func _is_single_body_calm(node: Node) -> bool:
	if node is RigidBody3D:
		var rb: RigidBody3D = node as RigidBody3D
		if rb.sleeping:
			return true
		if rb.linear_velocity.length_squared() > _linear_rest_sq:
			return false
		return rb.angular_velocity.length_squared() <= _angular_rest_sq
	return true
