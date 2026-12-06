extends RigidBody3D
## Proyectil de lanzacohetes con explosión de área física.

const LIFETIME := 6.0
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

var _damage := 180.0
var _explosion_radius := 6.0
var _speed := 45.0
var _owner_ref = null
var _lifetime := LIFETIME
var _exploded := false


func initialize(damage: float, radius: float, speed: float, owner) -> void:
	_damage = damage
	_explosion_radius = radius
	_speed = speed
	_owner_ref = owner
	linear_velocity = -global_transform.basis.z * _speed


func _ready() -> void:
	mass = 2.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)

	# Mesh visual (cilindro pequeño)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.08
	mesh.bottom_radius = 0.12
	mesh.height = 0.6
	mesh.radial_segments = 8
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.3, 0.3, 0.3, 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.4, 0.1, 1.0)
	material.emission_energy_multiplier = 2.0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.rotation = Vector3(PI * 0.5, 0, 0)
	add_child(instance)

	# Collision
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.15
	collision.shape = shape
	add_child(collision)

	# Trail particles
	var trail := GPUParticles3D.new()
	trail.name = "Trail"
	trail.amount = 30
	trail.lifetime = 0.5
	trail.local_coords = false
	var trail_mat := ParticleProcessMaterial.new()
	trail_mat.direction = Vector3(0, 0, 1)
	trail_mat.spread = 20.0
	trail_mat.initial_velocity_min = 0.2
	trail_mat.initial_velocity_max = 0.6
	trail_mat.gravity = Vector3(0, 2, 0)
	trail_mat.scale_min = 0.15
	trail_mat.scale_max = 0.25
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.5, 0.5, 0.5, 0.6))
	ramp.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	trail_mat.color_ramp = _ramp_texture(ramp)
	trail.process_material = trail_mat
	ParticleFX.apply(trail, 0.22)
	add_child(trail)


func _physics_process(delta: float) -> void:
	_lifetime -= delta
	if _lifetime <= 0.0 and not _exploded:
		_explode(global_position)


func _on_body_entered(body) -> void:
	if _exploded:
		return
	_explode(global_position)


func _explode(position3: Vector3) -> void:
	if _exploded:
		return
	_exploded = true
	_apply_explosion(position3)
	GlobalSignals.emit_explosion(position3, _explosion_radius, _damage)
	SfxManager.play_explosion(position3)
	_spawn_explosion_effect(position3)
	queue_free()


func _apply_explosion(center: Vector3) -> void:
	var space_state = get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = _explosion_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), center)
	query.collision_mask = 1 | 2 | 4  # world, vehicles, pedestrians
	var results := space_state.intersect_shape(query, 32)

	for result in results:
		var collider = result.collider
		if collider == _owner_ref or collider == self:
			continue
		var to_target: Vector3 = (collider.global_position - center)
		var dist: float = to_target.length()
		if dist < 0.1:
			dist = 0.1
		var falloff := clampf(1.0 - dist / _explosion_radius, 0.0, 1.0)
		var impact_damage := _damage * falloff
		var impulse_dir: Vector3 = to_target.normalized()
		var impulse_force: Vector3 = impulse_dir * (25.0 * falloff)

		if DamageUtil.apply(collider, impact_damage, impulse_force, _owner_ref != null):
			if collider.is_in_group("vehicles"):
				GlobalSignals.emit_vehicle_damaged(collider, impact_damage)
		elif collider is RigidBody3D:
			collider.apply_impulse(impulse_force * collider.mass, center - collider.global_position)


func _spawn_explosion_effect(position3: Vector3) -> void:
	# Esfera de fuego
	var particles := GPUParticles3D.new()
	particles.name = "Explosion"
	particles.one_shot = true
	particles.lifetime = 1.2
	particles.explosiveness = 1.0
	particles.amount = 80
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3.UP
	mat.spread = 180.0
	mat.initial_velocity_min = 15.0
	mat.initial_velocity_max = 25.0
	mat.gravity = Vector3(0, -5, 0)
	mat.scale_min = 1.0
	mat.scale_max = 2.0
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.9, 0.3, 1.0))
	ramp.set_color(0.3, Color(1.0, 0.5, 0.1, 1.0))
	ramp.set_color(0.7, Color(0.5, 0.2, 0.1, 0.8))
	ramp.set_color(1, Color(0.1, 0.1, 0.1, 0.0))
	mat.color_ramp = _ramp_texture(ramp)
	particles.process_material = mat
	ParticleFX.apply(particles, 1.6)
	get_tree().root.add_child(particles)
	particles.global_position = position3

	# Luz flash
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2, 1.0)
	light.light_energy = 8.0
	light.omni_range = _explosion_radius * 1.5
	light.shadow_enabled = false
	get_tree().root.add_child(light)
	light.global_position = position3
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.4)
	tween.tween_callback(light.queue_free)

	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free.bind())
	particles.add_child(timer)
	timer.start()

static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
