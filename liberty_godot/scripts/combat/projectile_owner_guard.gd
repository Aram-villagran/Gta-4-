class_name ProjectileOwnerGuard
extends RefCounted

## Prevents projectiles (rockets/grenades) from detonating on their shooter
## or carrier vehicle immediately after launch while moving forward (Anexo B #5).

const DEFAULT_ARMING_SECONDS: float = 0.14


static func register_exceptions(
	projectile: PhysicsBody3D, owner_node: Node, carrier_vehicle: Node = null
) -> void:
	if not is_instance_valid(projectile):
		return
	if is_instance_valid(owner_node) and owner_node is PhysicsBody3D:
		projectile.add_collision_exception_with(owner_node as PhysicsBody3D)
	if is_instance_valid(carrier_vehicle) and carrier_vehicle is PhysicsBody3D:
		projectile.add_collision_exception_with(carrier_vehicle as PhysicsBody3D)


static func should_ignore_hit(
	hit_body: Node,
	owner_node: Node,
	carrier_vehicle: Node,
	elapsed_sec: float,
	arming_sec: float = DEFAULT_ARMING_SECONDS
) -> bool:
	if not is_instance_valid(hit_body):
		return true
	if is_instance_valid(owner_node) and hit_body == owner_node:
		return true
	if is_instance_valid(carrier_vehicle) and hit_body == carrier_vehicle:
		return true
	if elapsed_sec < arming_sec and _is_descendant_of(hit_body, owner_node):
		return true
	if elapsed_sec < arming_sec and _is_descendant_of(hit_body, carrier_vehicle):
		return true
	return false


static func _is_descendant_of(candidate: Node, ancestor: Node) -> bool:
	if not is_instance_valid(candidate) or not is_instance_valid(ancestor):
		return false
	return ancestor.is_ancestor_of(candidate)
