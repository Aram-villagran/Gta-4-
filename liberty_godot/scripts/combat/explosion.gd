extends RefCounted
## Explosión compartida por cohetes, barriles y surtidores: daño radial con
## caída, impulso físico, señal global, sonido y efecto visual de fuego.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const FxPool := preload("res://scripts/visual/fx_pool.gd")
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


## Detona en `center` con el efecto completo. `source` queda inmune.
## `profile` permite ajustar el daño (borde, núcleo), el empuje físico y el
## fuego en el suelo; vacío conserva el comportamiento de los cohetes.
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
	# Los barriles detonan con `source` propio y no cuentan como el jugador;
	# el perfil puede declararlo explícitamente y sin perfil manda `source`.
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
			# El desplazamiento global se mide desde el origen del cuerpo; en un
			# sedán queda sobre el centro de masa y el brazo de palanca añade par.
			body.apply_impulse(push * body.mass * dv,
				Vector3.UP * VEHICLE_TIP_OFFSET)
		return
	if not profile.has("body_push") or falloff <= 0.0:
		return
	var force := lerpf(BODY_PUSH_MIN, BODY_PUSH_MAX,
		clampf(body.mass / BODY_MASS_REF, 0.0, 1.0))
	body.apply_central_impulse(push * force * falloff)


## Bola de fuego con destello, sacada de la reserva.
static func spawn_effect(host: Node3D, center: Vector3, radius: float) -> void:
	if host != null and host.is_inside_tree():
		FxPool.blast(center, 8.0, radius * 1.5)
