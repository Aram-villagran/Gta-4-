extends StaticBody3D
## Hidrante urbano: al recibir un disparo o un choque de vehículo revienta y
## lanza un chorro vertical de agua que empuja peatones y autos ligeros.

const SENSOR_RADIUS := 2.4
const JET_HEIGHT := 12.0
const PUSH_INTERVAL := 0.3
const JET_DURATION := 10.0
const JET_RADIUS := 3.2

var _burst := false
var _jet: Node3D = null
var _push_timer: Timer = null


func _ready() -> void:
	add_to_group("hydrants")
	_build_sensor()


func _build_sensor() -> void:
	var area := Area3D.new()
	area.name = "ImpactSensor"
	area.collision_layer = 0
	area.collision_mask = 2
	# Nadie detecta esta área como cuerpo: solo ella mira a los vehículos.
	area.monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = SENSOR_RADIUS
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.6, 0.0)
	area.add_child(collision)
	area.body_entered.connect(_on_body_entered)
	add_child(area)


func _on_body_entered(body) -> void:
	if _burst or not body.is_in_group("vehicles"):
		return
	if body.linear_velocity.length() > 2.5:
		burst()


func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	burst()


func burst() -> void:
	if _burst:
		return
	_burst = true
	_build_jet()
	_push_timer = Timer.new()
	_push_timer.wait_time = PUSH_INTERVAL
	_push_timer.autostart = true
	_push_timer.timeout.connect(_push_bodies)
	add_child(_push_timer)
	var stop := Timer.new()
	stop.wait_time = JET_DURATION
	stop.one_shot = true
	stop.timeout.connect(_stop_jet)
	add_child(stop)
	stop.start()


func _build_jet() -> void:
	_jet = Node3D.new()
	_jet.name = "WaterJet"
	_jet.position = Vector3(0.0, 0.9, 0.0)
	add_child(_jet)
	var particles := GPUParticles3D.new()
	particles.amount = 110
	particles.lifetime = 1.3
	particles.emitting = true
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = 6.0
	material.initial_velocity_min = JET_HEIGHT * 0.65
	material.initial_velocity_max = JET_HEIGHT
	material.gravity = Vector3(0.0, -9.8, 0.0)
	material.scale_min = 0.10
	material.scale_max = 0.22
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.82, 1.0, 0.9))
	ramp.set_color(1, Color(0.35, 0.6, 1.0, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	material.color_ramp = texture
	particles.process_material = material
	_jet.add_child(particles)

	var light := OmniLight3D.new()
	light.light_color = Color(0.5, 0.75, 1.0)
	light.light_energy = 2.0
	light.omni_range = 6.0
	light.shadow_enabled = false
	_jet.add_child(light)


func _push_bodies() -> void:
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = JET_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), global_position + Vector3.UP * 1.5)
	query.collision_mask = 2 | 4
	var results := space.intersect_shape(query, 16)
	var seen: Dictionary = {}
	for result in results:
		var body = result.collider
		if not (body is CollisionObject3D) or seen.has(body.get_instance_id()):
			continue
		seen[body.get_instance_id()] = true
		if body is RigidBody3D:
			var mass := minf((body as RigidBody3D).mass, 1800.0)
			body.apply_central_impulse(
				Vector3.UP * mass * 1.6 + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4)) * mass)
		elif body is CharacterBody3D:
			body.velocity = Vector3(body.velocity.x, 6.5, body.velocity.z)


func _stop_jet() -> void:
	if _push_timer != null:
		_push_timer.stop()
	if _jet != null:
		_jet.queue_free()
		_jet = null


func is_bursting() -> bool:
	return _burst and _jet != null
