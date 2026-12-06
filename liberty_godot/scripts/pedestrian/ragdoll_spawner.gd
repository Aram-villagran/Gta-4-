extends RefCounted
## Construye un ragdoll temporal (RigidBody3D con cápsula) en el lugar del
## peatón abatido y lo elimina solo al cabo de unos segundos.


static func spawn(parent: Node, transform3d: Transform3D, material: Material,
		impulse: Vector3, lifetime: float = 10.0) -> RigidBody3D:
	if parent == null:
		return null

	var ragdoll := RigidBody3D.new()
	ragdoll.name = "Ragdoll"
	ragdoll.mass = 80.0
	ragdoll.linear_velocity = impulse * 0.8
	ragdoll.angular_velocity = Vector3(
		randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
	ragdoll.linear_damp = 0.3
	ragdoll.angular_damp = 0.8

	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	ragdoll.add_child(instance)

	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	collision.shape = shape
	ragdoll.add_child(collision)

	parent.add_child(ragdoll)
	ragdoll.global_transform = transform3d

	var timer := Timer.new()
	timer.wait_time = lifetime
	timer.one_shot = true
	timer.timeout.connect(ragdoll.queue_free)
	ragdoll.add_child(timer)
	timer.start()
	return ragdoll
