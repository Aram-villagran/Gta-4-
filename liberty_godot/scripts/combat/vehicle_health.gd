extends Node3D
## Sistema de salud vehicular: humo → fuego → explosión con onda física.
## Se añade como hijo del vehículo. Puntos de daño: 100 → humo, 50 → fuego, 0 → explota.
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
## Salud máxima: el taller clandestino la sube a 200 con el blindaje.
var max_health: float = 100.0
const SMOKE_THRESHOLD := 70.0
const FIRE_THRESHOLD := 35.0
const EXPLODE_DELAY := 3.0
const EXPLOSION_RADIUS := 8.0
const EXPLOSION_DAMAGE := 200.0
## Chatarra: cuerpo inerte carbonizado que humea antes de reciclarse.
const SCRAP_LIFETIME := 20.0
const SCRAP_RECYCLE_DISTANCE := 60.0
const SCRAP_COLOR := Color(0.102, 0.102, 0.102, 1.0)
var health: float = max_health
var _burning := false
var _explosion_timer := -1.0
var _smoke_particles: GPUParticles3D = null
var _fire_particles: GPUParticles3D = null
var _exploded := false
var _vehicle_ref = null
var _scrap_time := 0.0
## Verdadero si el jugador causó daño: solo entonces la explosión es su crimen.
var _player_caused := false
func _ready() -> void:
	_vehicle_ref = get_parent()
	_create_effects()

func _process(delta: float) -> void:
	if _exploded:
		_update_scrap(delta)
		return

	if _explosion_timer > 0.0:
		_explosion_timer -= delta
		if _explosion_timer <= 0.0:
			_explode()

	_toggle_effects()

func _create_effects() -> void:
	# Humo negro
	_smoke_particles = GPUParticles3D.new()
	_smoke_particles.name = "Smoke"
	_smoke_particles.emitting = false
	_smoke_particles.amount = 25
	_smoke_particles.lifetime = 2.5
	_smoke_particles.explosiveness = 0.0
	_smoke_particles.position = Vector3(0, 0.6, -1.0)
	_smoke_particles.process_material = _make_material(
		Vector3.UP, 30.0, 1.5, Vector3(0, 1.5, 0), 1.2)
	var smoke_ramp := Gradient.new()
	smoke_ramp.set_color(0, Color(0.1, 0.1, 0.1, 0.8))
	smoke_ramp.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	(_smoke_particles.process_material as ParticleProcessMaterial).color_ramp = _ramp_texture(smoke_ramp)
	ParticleFX.apply(_smoke_particles, 0.8)
	add_child(_smoke_particles)

	# Fuego
	_fire_particles = GPUParticles3D.new()
	_fire_particles.name = "Fire"
	_fire_particles.emitting = false
	_fire_particles.amount = 40
	_fire_particles.lifetime = 0.8
	_fire_particles.explosiveness = 0.0
	_fire_particles.position = Vector3(0, 0.6, -1.0)
	_fire_particles.process_material = _make_material(
		Vector3.UP, 25.0, 2.5, Vector3(0, 3.0, 0), 0.6)
	var fire_ramp := Gradient.new()
	fire_ramp.set_color(0, Color(1.0, 0.8, 0.2, 1.0))
	fire_ramp.set_color(0.5, Color(1.0, 0.4, 0.1, 1.0))
	fire_ramp.set_color(1, Color(0.3, 0.1, 0.05, 0.0))
	(_fire_particles.process_material as ParticleProcessMaterial).color_ramp = _ramp_texture(fire_ramp)
	ParticleFX.apply(_fire_particles, 0.65)
	add_child(_fire_particles)

func _make_material(direction: Vector3, spread_deg: float, speed: float,
		gravity: Vector3, scale_factor: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.direction = direction
	mat.spread = spread_deg
	mat.initial_velocity_min = speed * 0.6
	mat.initial_velocity_max = speed
	mat.gravity = gravity
	mat.scale_min = scale_factor * 0.7
	mat.scale_max = scale_factor * 1.3
	return mat

func _toggle_effects() -> void:
	if _smoke_particles:
		_smoke_particles.emitting = health < SMOKE_THRESHOLD
		ParticleFX.thicken_smoke(_smoke_particles, inverse_lerp(SMOKE_THRESHOLD, FIRE_THRESHOLD, health))
	if _fire_particles:
		_fire_particles.emitting = health < FIRE_THRESHOLD and health > 0.0

	if health < FIRE_THRESHOLD and not _burning and not _exploded:
		_burning = true
		_explosion_timer = EXPLODE_DELAY
		GlobalSignals.emit_vehicle_fire_started(_vehicle_ref)

func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if _exploded:
		return
	health -= amount
	GlobalSignals.emit_vehicle_damaged(_vehicle_ref, amount)

	# Un roce no es delito: solo se recuerda la autoría para la explosión,
	# que es cuando el testigo sí tiene algo que denunciar.
	if from_player:
		_player_caused = true

func _explode() -> void:
	if _exploded or not is_instance_valid(_vehicle_ref):
		return
	_exploded = true
	var pos: Vector3 = _vehicle_ref.global_position

	_apply_blast(pos)

	GlobalSignals.emit_explosion(pos, EXPLOSION_RADIUS, EXPLOSION_DAMAGE, _player_caused)
	SfxManager.play_explosion(pos)

	# Efecto visual
	_spawn_explosion_visual(pos)

	# Avisar antes de convertirlo en chatarra: el GameManager expulsa al
	# conductor y lo mata si estaba dentro. La marca de autoría deja que los
	# testigos distingan un accidente de un crimen del jugador.
	_vehicle_ref.set_meta("player_caused", _player_caused)
	GlobalSignals.emit_vehicle_destroyed(_vehicle_ref)
	_make_scrap()


## Onda de la explosión: daño genérico a cuerpos y daño en cadena atenuado
## a los vehículos cercanos, siempre sin autodaño del vehículo origen.
func _apply_blast(pos: Vector3) -> void:
	var space_state = get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = EXPLOSION_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), pos)
	query.collision_mask = 1 | 2 | 4
	var results := space_state.intersect_shape(query, 32)
	for result in results:
		var collider = result.collider
		if collider == _vehicle_ref:
			continue
		var to_target: Vector3 = collider.global_position - pos
		var dist: float = maxf(to_target.length(), 0.1)
		if dist > EXPLOSION_RADIUS:
			continue
		var falloff := clampf(1.0 - dist / EXPLOSION_RADIUS, 0.0, 1.0)
		var impulse_dir: Vector3 = to_target.normalized()
		var impulse_force: Vector3 = impulse_dir * (30.0 * falloff) + Vector3.UP * (15.0 * falloff)
		# Sin exigir take_damage en la raíz: DamageUtil lo enruta a VehicleHealth.
		if collider.is_in_group("vehicles"):
			var chain_damage: float = VehicleChainExplosion.compute_blast_damage(
				dist, EXPLOSION_RADIUS, EXPLOSION_DAMAGE)
			# Daño estructural real (VehicleHealth) y sin atribución: el cuerpo
			# del coche no es un delincuente y `take_damage` en una patrulla
			# sumaba un `police_shot` falso por una cadena accidental.
			if chain_damage > 0.0:
				DamageUtil.apply(collider, chain_damage, impulse_force, false)
		elif collider.has_method("take_damage"):
			collider.take_damage(EXPLOSION_DAMAGE * falloff, impulse_force, _player_caused)

func _make_scrap() -> void:
	var vehicle = _vehicle_ref
	if not is_instance_valid(vehicle):
		return
	vehicle.remove_from_group("traffic")
	vehicle.remove_from_group("player_vehicle")
	vehicle.add_to_group("wrecks")
	if vehicle.get("controlled") != null:
		vehicle.controlled = false
	vehicle.engine_force = 0.0
	vehicle.brake = 0.0
	vehicle.set_physics_process(false)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = SCRAP_COLOR
	dark.roughness = 0.95
	for mesh in vehicle.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = dark
	for light in vehicle.find_children("*", "Light3D", true, false):
		(light as Light3D).visible = false
	var lights = vehicle.get_node_or_null("VehicleLights")
	if lights != null:
		lights.set_process(false)
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null:
		extras.set_physics_process(false)
	if _fire_particles:
		_fire_particles.emitting = false
	if _smoke_particles:
		_smoke_particles.emitting = true
	_scrap_time = 0.0


## La chatarra humea al menos 20 s y solo se recicla cuando el jugador ya no
## la tiene a la vista.
func _update_scrap(delta: float) -> void:
	if not is_instance_valid(_vehicle_ref):
		return
	if _smoke_particles:
		_smoke_particles.emitting = true
	_scrap_time += delta
	if _scrap_time < SCRAP_LIFETIME:
		return
	var player = get_tree().get_first_node_in_group("player")
	if player != null and is_instance_valid(player) \
			and player.global_position.distance_to(_vehicle_ref.global_position) \
			< SCRAP_RECYCLE_DISTANCE:
		return
	_vehicle_ref.queue_free()

func _spawn_explosion_visual(position3: Vector3) -> void:
	var particles := GPUParticles3D.new()
	particles.name = "VehicleExplosion"
	particles.one_shot = true
	particles.lifetime = 1.5
	particles.explosiveness = 1.0
	particles.amount = 100
	particles.process_material = _make_material(
		Vector3.UP, 180.0, 30.0, Vector3(0, -6, 0), 2.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.9, 0.3, 1.0))
	ramp.set_color(0.3, Color(1.0, 0.5, 0.1, 1.0))
	ramp.set_color(1, Color(0.1, 0.1, 0.1, 0.0))
	(particles.process_material as ParticleProcessMaterial).color_ramp = _ramp_texture(ramp)
	ParticleFX.apply(particles, 1.3)
	get_tree().root.add_child(particles)
	particles.global_position = position3
	_spawn_explosion_light(position3, particles)

func _spawn_explosion_light(position3: Vector3, particles: GPUParticles3D) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2, 1.0)
	light.light_energy = 10.0
	light.omni_range = EXPLOSION_RADIUS * 1.5
	light.shadow_enabled = false
	get_tree().root.add_child(light)
	light.global_position = position3
	# Tween de la luz, no del coche: si lo liberan antes, la luz se borra igual.
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.5)
	tween.tween_callback(light.queue_free)

	var timer := Timer.new()
	timer.wait_time = 2.5
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free.bind())
	particles.add_child(timer)
	timer.start()


## Reparación completa (taller Pay 'n' Spray): corta el humo, el fuego y la
## cuenta atrás de explosión antes de devolver la salud al máximo.
func repair() -> void:
	if _exploded:
		return
	health = max_health
	_burning = false
	_explosion_timer = -1.0
	_toggle_effects()


## Los bomberos sofocan el incendio antes de la cuenta atrás: el coche queda
## dañado y humeando, pero ya no arde ni explota.
func extinguish() -> void:
	if _exploded or not _burning:
		return
	_burning = false
	_explosion_timer = -1.0
	health = maxf(health, FIRE_THRESHOLD + 15.0)
	if _fire_particles:
		_fire_particles.emitting = false
	GlobalSignals.emit_vehicle_extinguished(_vehicle_ref)

func is_burning() -> bool:
	return _burning

func is_damaged() -> bool:
	return health < max_health

func get_health_percent() -> float:
	return clampf(health / max_health, 0.0, 1.0)

static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
