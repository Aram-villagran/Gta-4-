class_name VehicleChainExplosion
extends RefCounted

## Computes and applies attenuated blast damage from an exploding vehicle
## to neighboring vehicles without self-damage loops (Anexo B #1).

const MIN_BLAST_RADIUS: float = 0.5
const MIN_DAMAGE_THRESHOLD: float = 0.5


static func compute_blast_damage(
	distance: float, blast_radius: float, max_damage: float
) -> float:
	if blast_radius < MIN_BLAST_RADIUS or max_damage <= 0.0:
		return 0.0
	if distance < 0.0 or distance >= blast_radius:
		return 0.0
	var ratio: float = 1.0 - (distance / blast_radius)
	var scaled: float = max_damage * ratio * ratio
	if scaled < MIN_DAMAGE_THRESHOLD:
		return 0.0
	return scaled


static func apply_chain_blast(
	source_vehicle: Node3D,
	candidates: Array,
	blast_radius: float,
	max_damage: float
) -> int:
	if not is_instance_valid(source_vehicle):
		return 0
	var origin: Vector3 = source_vehicle.global_position \
		if source_vehicle.is_inside_tree() else source_vehicle.position
	var affected_count: int = 0
	for item: Variant in candidates:
		if not (item is Node3D):
			continue
		var target: Node3D = item as Node3D
		if not _is_valid_blast_target(source_vehicle, target):
			continue
		var target_pos: Vector3 = target.global_position \
			if target.is_inside_tree() else target.position
		var dist: float = origin.distance_to(target_pos)
		var dmg: float = compute_blast_damage(dist, blast_radius, max_damage)
		if dmg <= 0.0:
			continue
		target.call(&"take_damage", dmg)
		affected_count += 1
	return affected_count


static func _is_valid_blast_target(source_vehicle: Node3D, target: Node3D) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	if target == source_vehicle:
		return false
	if source_vehicle.is_ancestor_of(target) or target.is_ancestor_of(source_vehicle):
		return false
	return target.has_method(&"take_damage")
