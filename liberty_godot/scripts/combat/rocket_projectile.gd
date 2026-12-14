extends RigidBody3D
## Proyectil de lanzacohetes con explosión de área física.

const LIFETIME := 6.0
const Explosion := preload("res://scripts/combat/explosion.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

var _damage := 180.0
var _explosion_radius := 6.0
var _speed := 45.0
var _owner_ref = null
var _carrier_vehicle = null
var _elapsed_sec := 0.0
var _lifetime := LIFETIME
var _exploded := false


func initialize(damage: float, radius: float, speed: float, owner,
		carrier_vehicle = null) -> void:
	_damage = damage
	_explosion_radius = radius
	_speed = speed
	_owner_ref = owner
	_carrier_vehicle = carrier_vehicle
	if _carrier_vehicle == null and _owner_ref is VehicleBody3D:
		_carrier_vehicle = _owner_ref
	_elapsed_sec = 0.0
	linear_velocity = -global_transform.basis.z * _speed
	ProjectileOwnerGuard.register_exceptions(self, _owner_ref, _carrier_vehicle)


func _ready() -> void:
	mass = 2.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)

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

	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.15
	collision.shape = shape
	add_child(collision)
	_build_trail()


func _build_trail() -> void:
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
	_elapsed_sec += delta
	_lifetime -= delta
	if _lifetime <= 0.0 and not _exploded:
		_explode(global_position)


func _on_body_entered(body) -> void:
	if _exploded:
		return
	if ProjectileOwnerGuard.should_ignore_hit(body, _owner_ref, _carrier_vehicle, _elapsed_sec):
		return
	_explode(global_position)


func _explode(position3: Vector3) -> void:
	if _exploded:
		return
	_exploded = true
	Explosion.detonate(self, position3, _explosion_radius, _damage, _owner_ref)
	queue_free()


static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
