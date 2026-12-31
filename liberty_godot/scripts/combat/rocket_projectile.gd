extends "res://scripts/visual/loose_body.gd"
## Cohete con explosión de área. Reserva fija: disparar no crea ningún nodo.

const Explosion := preload("res://scripts/combat/explosion.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const SELF_PATH := "res://scripts/combat/rocket_projectile.gd"

const COPIES := 6
const LIFETIME := 6.0

static var _pool: Array = []
static var _turn := 0

var _damage := 0.0
var _explosion_radius := 0.0
var _owner_ref = null
var _carrier_vehicle = null
var _elapsed_sec := 0.0
var _trail: GPUParticles3D = null


static func warm_up() -> void:
	_pool.resize(COPIES)
	for turn in COPIES:
		take(_pool, turn, _build)


## Lanza un cohete desde `origin`. Ni `owner` ni su vehículo lo detonan al salir.
static func fire(origin: Vector3, direction: Vector3, speed: float, damage: float,
		radius: float, owner, carrier = null) -> RigidBody3D:
	if _pool.is_empty():
		warm_up()
	var rocket := take(_pool, _turn, _build)
	_turn = (_turn + 1) % COPIES
	rocket._forget_owner()
	rocket._damage = damage
	rocket._explosion_radius = radius
	rocket._owner_ref = owner
	rocket._carrier_vehicle = owner if carrier == null and owner is VehicleBody3D else carrier
	rocket._elapsed_sec = 0.0
	rocket.on_end = rocket._explode
	var side := Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	rocket.launch(Transform3D(Basis.looking_at(direction, side), origin), LIFETIME,
		direction * speed, Vector3.ZERO)
	rocket._trail.restart()
	rocket._trail.emitting = true
	ProjectileOwnerGuard.register_exceptions(rocket, owner, rocket._carrier_vehicle)
	return rocket


func _physics_process(delta: float) -> void:
	_elapsed_sec += delta
	super(delta)


func _on_touched(other: Node) -> void:
	if not ProjectileOwnerGuard.should_ignore_hit(other, _owner_ref, _carrier_vehicle,
			_elapsed_sec):
		finish()


func _explode(at: Vector3) -> void:
	Explosion.detonate(self, at, _explosion_radius, _damage, _owner_ref)


func _park() -> void:
	super()
	if not active:
		_trail.emitting = false
		_forget_owner()


func _forget_owner() -> void:
	for body in get_collision_exceptions():
		remove_collision_exception_with(body)
	remove_from_group("police_rockets")


static func _build() -> RigidBody3D:
	var rocket: RigidBody3D = load(SELF_PATH).new()
	rocket.mass = 2.0
	rocket.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	rocket.continuous_cd = true
	rocket.contact_monitor = true
	rocket.max_contacts_reported = 4
	var skin := MeshInstance3D.new()
	skin.mesh = _build_mesh()
	skin.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	rocket.add_child(skin)
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.15
	collision.shape = shape
	rocket.add_child(collision)
	rocket._trail = _build_trail()
	rocket.add_child(rocket._trail)
	return rocket


static func _build_mesh() -> CylinderMesh:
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
	return mesh


static func _build_trail() -> GPUParticles3D:
	var trail := GPUParticles3D.new()
	trail.name = "Trail"
	trail.emitting = false
	trail.amount = 30
	trail.lifetime = 0.5
	trail.local_coords = false
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3(0.0, 0.0, 1.0)
	material.spread = 20.0
	material.initial_velocity_min = 0.2
	material.initial_velocity_max = 0.6
	material.gravity = Vector3(0.0, 2.0, 0.0)
	material.scale_min = 0.15
	material.scale_max = 0.25
	material.color_ramp = ParticleFX.ramp([0.0, 1.0],
		[Color(0.5, 0.5, 0.5, 0.6), Color(0.2, 0.2, 0.2, 0.0)])
	trail.process_material = material
	ParticleFX.apply(trail, 0.22)
	return trail
