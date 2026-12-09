extends RefCounted
## Punto único de montaje de los efectos visuales de un vehículo:
## luces funcionales y chispas en choques metal-metal.

const VehicleLights := preload("res://scripts/visual/vehicle_lights.gd")
const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const VehicleAudio := preload("res://scripts/vehicle/vehicle_audio_driver.gd")
const ChassisDynamics := preload("res://scripts/vehicle/chassis_dynamics.gd")


static func attach(vehicle: RigidBody3D) -> void:
	ChassisDynamics.attach(vehicle)
	if vehicle.get_node_or_null("VehicleLights") != null:
		return
	var lights := VehicleLights.new()
	lights.name = "VehicleLights"
	vehicle.add_child(lights)
	# Motor multicapa solo donde hay caja de cambios: el tráfico anónimo no
	# multiplica reproductores y el jugador sí oye su motor por capas.
	if "drivetrain" in vehicle and vehicle.get("drivetrain") != null:
		VehicleAudio.attach(vehicle)
	vehicle.contact_monitor = true
	vehicle.max_contacts_reported = 4
	vehicle.body_entered.connect(_on_body_entered.bind(vehicle))


## Humo de neumático para derrapes y freno de mano. En headless no se crea:
## sin render no hay nada que ver y no se dejan partículas vivas al cerrar.
static func attach_skid_smoke(vehicle: RigidBody3D) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var smoke := GPUParticles3D.new()
	smoke.name = "SkidSmoke"
	smoke.emitting = false
	smoke.amount = 16
	smoke.lifetime = 0.8
	smoke.local_coords = false
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 30.0
	mat.initial_velocity_min = 0.6
	mat.initial_velocity_max = 1.8
	mat.gravity = Vector3(0, 0.8, 0)
	mat.scale_min = 0.5
	mat.scale_max = 1.1
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.55, 0.58, 0.55))
	ramp.set_color(1, Color(0.7, 0.7, 0.72, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	mat.color_ramp = texture
	smoke.process_material = mat
	ParticleFX.apply(smoke, 0.9)
	smoke.position = Vector3(0, 0.35, 1.2)
	vehicle.add_child(smoke)
	return smoke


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
