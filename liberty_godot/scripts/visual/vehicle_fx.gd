extends RefCounted
## Punto único de montaje de los efectos visuales de un vehículo:
## luces funcionales y chispas en choques metal-metal.

const VehicleLights := preload("res://scripts/visual/vehicle_lights.gd")
const ImpactFX := preload("res://scripts/visual/impact_fx.gd")


static func attach(vehicle: RigidBody3D) -> void:
	if vehicle.get_node_or_null("VehicleLights") != null:
		return
	var lights := VehicleLights.new()
	lights.name = "VehicleLights"
	vehicle.add_child(lights)
	vehicle.contact_monitor = true
	vehicle.max_contacts_reported = 4
	vehicle.body_entered.connect(_on_body_entered.bind(vehicle))


static func _on_body_entered(other: Node, vehicle: RigidBody3D) -> void:
	if other == null or not other.is_in_group("vehicles"):
		return
	if vehicle.linear_velocity.length() < 4.0:
		return
	var tree := vehicle.get_tree()
	if tree == null:
		return
	var point: Vector3 = vehicle.global_position + Vector3.UP * 0.45
	ImpactFX.sparks(tree.root, point, Vector3.UP)
