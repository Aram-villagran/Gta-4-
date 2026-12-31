extends RefCounted
## Proyectiles especiales y poderes: granadas, cócteles Molotov con fuego
## persistente y el Cañón de Pulso Gravitacional. Salen de reservas fijas.

const Explosion := preload("res://scripts/combat/explosion.gd")
const GroundFire := preload("res://scripts/combat/ground_fire.gd")
const FxPool := preload("res://scripts/visual/fx_pool.gd")
const LooseBody := preload("res://scripts/visual/loose_body.gd")

const FIRE_DAMAGE := 9.0
const FIRE_DURATION := 6.0
const GRENADE_FUSE := 2.2
const MOLOTOV_TIME := 4.0
const THROWN_COPIES := 4
const RING_GROWTH := 9.0

static var _grenades: Array = []
static var _molotovs: Array = []
static var _turn := 0
static var _ring: MeshInstance3D = null


## Proyectiles y aro del pulso listos antes del primer uso.
static func warm_up() -> void:
	_grenades.resize(THROWN_COPIES)
	_molotovs.resize(THROWN_COPIES)
	for turn in THROWN_COPIES:
		LooseBody.take(_grenades, turn, _build_grenade)
		LooseBody.take(_molotovs, turn, _build_molotov)
	_pulse_ring()


static func throw_grenade(host: Node3D, origin: Vector3, direction: Vector3,
		damage: float, radius: float, owner) -> RigidBody3D:
	return _throw(_grenades, _build_grenade, host, Transform3D(Basis(), origin),
		direction.normalized() * 18.0, GRENADE_FUSE, func(center: Vector3) -> void:
			if is_instance_valid(host):
				Explosion.detonate(host, center, radius, damage, owner))


static func throw_molotov(host: Node3D, origin: Vector3, direction: Vector3,
		owner, _damage: float, radius: float) -> RigidBody3D:
	return _throw(_molotovs, _build_molotov, host, Transform3D(Basis(), origin),
		direction.normalized() * 15.0, MOLOTOV_TIME, func(center: Vector3) -> void:
			if is_instance_valid(host):
				spawn_fire(host, center, radius, FIRE_DURATION, FIRE_DAMAGE, owner))


## Columna de fuego persistente que quema a todo lo que entre en su radio.
static func spawn_fire(host: Node3D, center: Vector3, radius: float,
		duration: float = FIRE_DURATION, damage: float = FIRE_DAMAGE,
		owner = null) -> Node3D:
	return GroundFire.molotov(host, center, radius, duration, damage, owner)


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
	_spawn_pulse_ring(center)
	return lifted


static func _throw(pool: Array, build: Callable, host: Node3D, from: Transform3D,
		speed: Vector3, seconds: float, on_end: Callable) -> RigidBody3D:
	if host == null or not host.is_inside_tree():
		return null
	if pool.is_empty():
		warm_up()
	var body := LooseBody.take(pool, _turn, build)
	_turn += 1
	body.on_end = on_end
	body.launch(from, seconds, speed + Vector3.UP * 2.5,
		Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), 0.0))
	return body


static func _build_grenade() -> RigidBody3D:
	return _build_thrown(Color(0.16, 0.22, 0.12), 0.16)


## El molotov revienta al primer contacto y la granada solo por su mecha.
static func _build_molotov() -> RigidBody3D:
	var body := _build_thrown(Color(0.45, 0.28, 0.08), 0.12)
	body.contact_monitor = true
	body.max_contacts_reported = 3
	body.on_touch = true
	return body


static func _build_thrown(color: Color, radius: float) -> RigidBody3D:
	var body := LooseBody.new()
	body.mass = 1.2
	body.continuous_cd = true
	body.linear_damp = 0.1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = material
	var skin := MeshInstance3D.new()
	skin.mesh = mesh
	body.add_child(skin)
	var shape := SphereShape3D.new()
	shape.radius = radius
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	return body


static func _spawn_pulse_ring(center: Vector3) -> void:
	var ring := _pulse_ring()
	ring.global_position = center
	ring.scale = Vector3.ONE
	ring.visible = true
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE * RING_GROWTH, 0.5)
	tween.tween_callback(ring.hide)


static func _pulse_ring() -> MeshInstance3D:
	if is_instance_valid(_ring):
		return _ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.8, 1.0, 0.7)
	material.emission_enabled = true
	material.emission = Color(0.3, 0.7, 1.0)
	material.emission_energy_multiplier = 3.0
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var torus := TorusMesh.new()
	torus.inner_radius = 0.8
	torus.outer_radius = 1.0
	torus.material = material
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.visible = false
	FxPool.shared().add_child(_ring)
	return _ring
