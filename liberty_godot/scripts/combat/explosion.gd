extends RefCounted
## Explosión compartida por cohetes, barriles y surtidores: daño radial con
## caída, impulso físico, señal global, sonido y efecto visual de fuego.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const GroundFire := preload("res://scripts/combat/ground_fire.gd")

## Impulso de los cuerpos sueltos: 900 N·s en los ligeros y 1400 N·s a
## partir de 150 kg.
const BODY_PUSH_MIN := 900.0
const BODY_PUSH_MAX := 1400.0
const BODY_MASS_REF := 150.0
const VEHICLE_LIFT := 0.35
## Punto de aplicación del empuje a vehículos: en un sedán queda ligeramente
## por encima del centro de masa, así que además de subirlo lo puede volcar.
const VEHICLE_TIP_OFFSET := 0.4

## Bajo el suelo de la ciudad: el precalentamiento no se ve.
const PREWARM_AT := Vector3(0.0, -60.0, 0.0)

static var headless_test_mode: bool = false
## Compartidos por todas las explosiones: si nadie usa el material de fuego, Godot
## libera su shader y la siguiente explosión lo compila otra vez en plena partida.
static var _fire: ParticleProcessMaterial = null
static var _puff: Mesh = null


## Detona en `center` con el efecto completo. `source` queda inmune.
## `profile` permite ajustar el daño (borde, núcleo), el empuje físico y el
## fuego en el suelo. Vacío conserva el comportamiento de los cohetes.
static func detonate(host: Node3D, center: Vector3, radius: float, damage: float,
		source, profile := {}) -> void:
	if host == null or not host.is_inside_tree():
		return
	apply_blast(host, center, radius, damage, source, profile)
	# Solo se culpa al jugador de lo suyo, no de los cohetes del blindado.
	var by_player: bool = is_instance_valid(source) and source is Node and source.is_in_group("player")
	GlobalSignals.emit_explosion(center, radius, damage, bool(profile.get("from_player", by_player)))
	SfxManager.play_explosion(center)
	spawn_effect(host, center, radius)
	if not profile.is_empty():
		GroundFire.spawn(host, center, float(profile.get("fire_radius", 2.0)))


## Solo el daño físico de la onda expansiva, sin efectos.
static func apply_blast(host: Node3D, center: Vector3, radius: float, damage: float,
		source, profile := {}) -> void:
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
	# Los barriles detonan con `source` propio y no cuentan como el jugador.
	# El perfil puede declararlo explícitamente y sin perfil manda `source`.
	var from_player := bool(profile.get("from_player", source != null))
	for result in results:
		var collider = result.collider
		if not (collider is Node3D) or collider == source or collider == host:
			continue
		var id: int = collider.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		_hit_target(collider, center, radius, damage, from_player, profile)


## Daño y empuje a un cuerpo alcanzado, según su distancia al centro.
static func _hit_target(collider: Node3D, center: Vector3, radius: float, damage: float,
		from_player: bool, profile: Dictionary) -> void:
	var edge_damage := float(profile.get("edge_damage", -1.0))
	var core_radius := float(profile.get("core_radius", 0.0))
	var to_target: Vector3 = collider.global_position - center
	var distance := to_target.length()
	if distance > radius:
		return
	var falloff := 1.0
	if distance > core_radius:
		falloff = clampf(1.0 - (distance - core_radius)
			/ maxf(radius - core_radius, 0.01), 0.0, 1.0)
	var impact := damage * falloff
	if edge_damage >= 0.0:
		impact = lerpf(edge_damage, damage, falloff)
	var direction := to_target.normalized() if distance > 0.01 else Vector3.UP
	var impulse := direction * (25.0 * falloff)
	# vehicle_damaged lo emite solo VehicleHealth (dueño de la salud):
	# DamageUtil ya lo enrutó ahí, emitirlo aquí lo duplicaba.
	var handled := DamageUtil.apply(collider, impact, impulse, from_player)
	if collider is RigidBody3D:
		if profile.is_empty():
			if not handled:
				collider.apply_impulse(impulse * collider.mass,
					center - collider.global_position)
		else:
			_push_body(collider as RigidBody3D, direction, falloff, profile)


## Impulso por cambio de velocidad: los vehículos suben varios m/s y pueden
## volcar por el par, y los cuerpos sueltos reciben entre 900 y 1400 N·s,
## ambos lineales al borde.
static func _push_body(body: RigidBody3D, direction: Vector3, falloff: float,
		profile: Dictionary) -> void:
	var push := (direction + Vector3.UP * VEHICLE_LIFT).normalized()
	if body.is_in_group("vehicles"):
		var dv := float(profile.get("vehicle_push", 0.0)) * falloff
		if dv > 0.0:
			# El desplazamiento global se mide desde el origen del cuerpo. En un
			# sedán queda sobre el centro de masa y el brazo de palanca añade par.
			body.apply_impulse(push * body.mass * dv,
				Vector3.UP * VEHICLE_TIP_OFFSET)
		return
	if not profile.has("body_push") or falloff <= 0.0:
		return
	var force := lerpf(BODY_PUSH_MIN, BODY_PUSH_MAX,
		clampf(body.mass / BODY_MASS_REF, 0.0, 1.0))
	body.apply_central_impulse(push * force * falloff)


## Lanza una explosión solo visual fuera de la vista para dejar compilado su shader.
## En diferido: durante la carga la raíz todavía no admite hijos. Se limpia sola.
static func prewarm(host: Node3D) -> void:
	spawn_effect.call_deferred(host, PREWARM_AT, 1.0)


## Bola de fuego, flash de luz y humo. Se limpia solo.
static func spawn_effect(host: Node3D, center: Vector3, radius: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	# En headless no se crean partículas, luces, temporizadores ni tweens,
	# salvo en modo de prueba para validar la lógica y limpieza de nodos.
	if DisplayServer.get_name() == "headless" and not headless_test_mode:
		return
	var tree := host.get_tree()
	var particles := GPUParticles3D.new()
	particles.name = "Explosion"
	particles.one_shot = true
	particles.lifetime = 1.2
	particles.explosiveness = 1.0
	particles.amount = 80
	if _fire == null:
		_fire = _fire_material()
		ParticleFX.apply(particles, 1.6)
		_puff = particles.draw_pass_1
	particles.process_material = _fire
	particles.draw_pass_1 = _puff
	tree.root.add_child(particles)
	particles.global_position = center
	_spawn_flash(tree, center, radius)

	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free)
	particles.add_child(timer)
	timer.start()


## Material de la bola de fuego: chispas radiales que pasan de amarillo a humo.
static func _fire_material() -> ParticleProcessMaterial:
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
	ramp.set_color(1, Color(0.1, 0.1, 0.1, 0.0))
	ramp.add_point(0.3, Color(1.0, 0.5, 0.1, 1.0))
	ramp.add_point(0.7, Color(0.5, 0.2, 0.1, 0.8))
	mat.color_ramp = _ramp_texture(ramp)
	return mat


## Destello de luz que se apaga en 0,4 s y se libera solo.
static func _spawn_flash(tree: SceneTree, center: Vector3, radius: float) -> void:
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


static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
