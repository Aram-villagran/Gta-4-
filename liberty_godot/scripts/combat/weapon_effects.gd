extends RefCounted
## Proyectiles especiales y poderes: granadas, cócteles Molotov con fuego
## persistente y el Cañón de Pulso Gravitacional.

const Explosion := preload("res://scripts/combat/explosion.gd")
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

const FIRE_TICK := 0.4
const FIRE_DAMAGE := 9.0
const FIRE_DURATION := 6.0


static func throw_grenade(host: Node3D, origin: Vector3, direction: Vector3,
		damage: float, radius: float, owner) -> RigidBody3D:
	var body := _projectile(host, origin, direction, 18.0,
		Color(0.16, 0.22, 0.12), 0.16)
	if body == null:
		return null
	var timer := Timer.new()
	timer.wait_time = 2.2
	timer.one_shot = true
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(body):
			return
		var center := body.global_position
		body.queue_free()
		if is_instance_valid(host):
			Explosion.detonate(host, center, radius, damage, owner))
	body.add_child(timer)
	timer.start()
	return body


static func throw_molotov(host: Node3D, origin: Vector3, direction: Vector3,
		owner, damage: float, radius: float) -> RigidBody3D:
	var body := _projectile(host, origin, direction, 15.0,
		Color(0.45, 0.28, 0.08), 0.12)
	if body == null:
		return null
	var shatter := func(_other) -> void:
		_shatter_molotov(body, host, owner, damage, radius)
	body.body_entered.connect(shatter)
	var timer := Timer.new()
	timer.wait_time = 4.0
	timer.one_shot = true
	timer.timeout.connect(func() -> void:
		_shatter_molotov(body, host, owner, damage, radius))
	body.add_child(timer)
	timer.start()
	return body


static func _shatter_molotov(body: RigidBody3D, host: Node3D, owner,
		damage: float, radius: float) -> void:
	# Bordillo y peatón pueden entrar en el mismo frame: un solo fuego.
	if not is_instance_valid(body) or body.is_queued_for_deletion() \
			or bool(body.get_meta(&"shattered", false)):
		return
	body.set_meta(&"shattered", true)
	var center := body.global_position
	body.queue_free()
	if is_instance_valid(host):
		spawn_fire(host, center, radius, FIRE_DURATION, FIRE_DAMAGE, owner)


## Columna de fuego persistente que quema a todo lo que entre en su radio.
static func spawn_fire(host: Node3D, center: Vector3, radius: float,
		duration: float = FIRE_DURATION, damage: float = FIRE_DAMAGE,
		owner = null) -> Node3D:
	if host == null or not host.is_inside_tree():
		return null
	var root := host.get_tree().root
	var fire := Node3D.new()
	fire.name = "MolotovFire"
	root.add_child(fire)
	fire.global_position = center
	_build_flames(fire, radius)

	var _tick_guard: MolotovTickGuard = MolotovTickGuard.new(1)
	var timer := Timer.new()
	timer.wait_time = FIRE_TICK
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if is_instance_valid(host):
			_apply_fire(host, center, radius, damage, owner, _tick_guard))
	fire.add_child(timer)

	var life := Timer.new()
	life.wait_time = duration
	life.one_shot = true
	life.timeout.connect(fire.queue_free)
	fire.add_child(life)
	life.start()
	return fire


static func _apply_fire(host: Node3D, center: Vector3, radius: float,
		damage: float, owner, _tick_guard: MolotovTickGuard) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), center)
	query.collision_mask = 1 | 2 | 4
	var results := host.get_world_3d().direct_space_state.intersect_shape(query, 32)
	var seen: Dictionary = {}
	for result in results:
		var collider = result.collider
		if not (collider is Node3D) or collider == owner or collider == host:
			continue
		if seen.has(collider.get_instance_id()):
			continue
		seen[collider.get_instance_id()] = true
		if not _tick_guard.try_register_hit(collider):
			continue
		var impulse := Vector3.UP * 2.0
		if DamageUtil.apply(collider, damage, impulse, owner != null):
			if collider.is_in_group("vehicles"):
				GlobalSignals.emit_vehicle_damaged(collider, damage)


## Onda gravitacional: levanta autos y NPCs en un radio amplio.
static func gravity_pulse(host: Node3D, origin: Vector3, direction: Vector3,
		radius: float, owner) -> int:
	if host == null or not host.is_inside_tree():
		return 0
	var center := origin + direction * radius * 0.6
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), center)
	query.collision_mask = 2 | 4
	var results := host.get_world_3d().direct_space_state.intersect_shape(query, 48)
	var lifted := 0
	var seen: Dictionary = {}
	for result in results:
		var collider = result.collider
		if not (collider is CollisionObject3D) or collider == owner:
			continue
		if seen.has(collider.get_instance_id()):
			continue
		seen[collider.get_instance_id()] = true
		if collider is RigidBody3D:
			var body := collider as RigidBody3D
			var lift := Vector3.UP * body.mass * 7.5 + direction * body.mass * 4.0
			body.apply_central_impulse(lift)
			body.apply_torque_impulse(Vector3(
				randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
				randf_range(-1.0, 1.0)) * body.mass * 2.0)
			lifted += 1
		elif collider is CharacterBody3D:
			var walker := collider as CharacterBody3D
			walker.velocity = Vector3(walker.velocity.x, 9.5, walker.velocity.z)
			lifted += 1
	_spawn_pulse_ring(host, center)
	return lifted


static func _projectile(host: Node3D, origin: Vector3, direction: Vector3,
		speed: float, color: Color, radius: float) -> RigidBody3D:
	if host == null or not host.is_inside_tree():
		return null
	var body := RigidBody3D.new()
	body.mass = 1.2
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 3
	body.linear_damp = 0.1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)
	var shape := SphereShape3D.new()
	shape.radius = radius
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	host.get_tree().root.add_child(body)
	body.global_position = origin
	body.linear_velocity = direction.normalized() * speed \
		+ Vector3.UP * (2.5 if speed < 20.0 else 0.0)
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), 0)
	return body


static func _build_flames(fire: Node3D, radius: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 56
	particles.lifetime = 0.9
	particles.emitting = true
	particles.position = Vector3.UP * 0.4
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = 22.0
	material.initial_velocity_min = 2.5
	material.initial_velocity_max = 5.0
	material.gravity = Vector3(0, 1.2, 0)
	material.scale_min = 0.8
	material.scale_max = 1.6
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	material.emission_sphere_radius = radius * 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.25, 1.0))
	ramp.set_color(0.4, Color(1.0, 0.45, 0.1, 0.9))
	ramp.set_color(1, Color(0.25, 0.08, 0.03, 0.0))
	material.color_ramp = _ramp_texture(ramp)
	particles.process_material = material
	ParticleFX.apply(particles, 1.2)
	fire.add_child(particles)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 3.5
	light.omni_range = radius * 2.0
	light.shadow_enabled = false
	light.position = Vector3.UP * 0.6
	fire.add_child(light)
	var flicker := light.create_tween().set_loops()
	flicker.tween_property(light, "light_energy", 2.2, 0.18)
	flicker.tween_property(light, "light_energy", 3.8, 0.22)


static func _spawn_pulse_ring(host: Node3D, center: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.8
	torus.outer_radius = 1.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.8, 1.0, 0.7)
	material.emission_enabled = true
	material.emission = Color(0.3, 0.7, 1.0)
	material.emission_energy_multiplier = 3.0
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.material = material
	ring.mesh = torus
	host.get_tree().root.add_child(ring)
	ring.global_position = center
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE * 9.0, 0.5)
	tween.tween_callback(ring.queue_free)


static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
