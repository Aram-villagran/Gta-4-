extends RefCounted
## Explosión compartida por cohetes, barriles y surtidores: daño radial con
## caída, impulso físico, señal global, sonido y efecto visual de fuego.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")


## Detona en `center` con el efecto completo. `source` queda inmune.
static func detonate(host: Node3D, center: Vector3, radius: float, damage: float,
		source) -> void:
	if host == null or not host.is_inside_tree():
		return
	apply_blast(host, center, radius, damage, source)
	GlobalSignals.emit_explosion(center, radius, damage)
	SfxManager.play_explosion(center)
	spawn_effect(host, center, radius)


## Solo el daño físico de la onda expansiva, sin efectos.
static func apply_blast(host: Node3D, center: Vector3, radius: float, damage: float,
		source) -> void:
	if host == null or not host.is_inside_tree() or radius <= 0.0:
		return
	var space_state := host.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), center)
	query.collision_mask = 1 | 2 | 4  # mundo, vehículos y peatones
	var results := space_state.intersect_shape(query, 48)

	var seen: Dictionary = {}
	for result in results:
		var collider = result.collider
		if not (collider is Node3D) or collider == source or collider == host:
			continue
		var id: int = collider.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		var to_target: Vector3 = collider.global_position - center
		var distance := to_target.length()
		if distance > radius:
			continue
		var falloff := clampf(1.0 - distance / radius, 0.0, 1.0)
		var impact := damage * falloff
		var direction := to_target.normalized() if distance > 0.01 else Vector3.UP
		var impulse := direction * (25.0 * falloff)
		if DamageUtil.apply(collider, impact, impulse, source != null):
			if collider.is_in_group("vehicles"):
				GlobalSignals.emit_vehicle_damaged(collider, impact)
		elif collider is RigidBody3D:
			collider.apply_impulse(impulse * collider.mass,
				center - collider.global_position)


## Bola de fuego, flash de luz y humo; se limpia solo.
static func spawn_effect(host: Node3D, center: Vector3, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var tree := host.get_tree()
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
	tree.root.add_child(particles)
	particles.global_position = center

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 8.0
	light.omni_range = radius * 1.5
	light.shadow_enabled = false
	tree.root.add_child(light)
	light.global_position = center
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.4)
	tween.tween_callback(light.queue_free)

	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free)
	particles.add_child(timer)
	timer.start()


static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
