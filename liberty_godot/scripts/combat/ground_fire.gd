extends Node3D
## Fuego en el suelo tras la explosión de un barril o surtidor: daño de área
## durante 4 s a 9 por segundo y humo durante 8 s. En headless solo corre el
## temporizador; no crea partículas.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

const FIRE_TIME := 4.0
const SMOKE_TIME := 8.0
const TICK := 0.5
const DAMAGE_PER_SECOND := 9.0

var source: Node = null
var radius := 2.0
var _time := 0.0
var _tick := 0.0
## Emisor del fuego (el primero de `_build_visuals`) para apagarlo con el daño.
var _fire_emitter: GPUParticles3D = null


static func spawn(host: Node3D, center: Vector3, size: float = 2.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var fire: Node3D = load("res://scripts/combat/ground_fire.gd").new()
	fire.radius = size
	fire.source = host
	host.get_tree().root.add_child(fire)
	fire.global_position = center


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_build_visuals()


func _process(delta: float) -> void:
	_time += delta
	if _time < FIRE_TIME:
		_tick -= delta
		if _tick <= 0.0:
			_tick = TICK
			_burn()
	if _time >= FIRE_TIME and _fire_emitter != null:
		_fire_emitter.emitting = false
		_fire_emitter = null
	if _time >= SMOKE_TIME:
		queue_free()


## Media décima de segundo de fuego sobre todo lo que siga dentro del área.
func _burn() -> void:
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), global_position)
	query.collision_mask = 1 | 2 | 4
	var seen: Dictionary = {}
	for result in space.intersect_shape(query, 16):
		var collider = result.collider
		if not (collider is Node3D) or collider == self:
			continue
		if source != null and is_instance_valid(source) and collider == source:
			continue
		var id: int = collider.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		if collider.global_position.distance_to(global_position) > radius + 0.8:
			continue
		DamageUtil.apply(collider, DAMAGE_PER_SECOND * TICK, Vector3.ZERO, false)


func _build_visuals() -> void:
	_fire_emitter = _add_emitter(1.0, FIRE_TIME, 1.1,
		Color(1.0, 0.6, 0.15, 0.9), Color(0.3, 0.12, 0.05, 0.0))
	_add_emitter(3.6, SMOKE_TIME, 0.9, Color(0.12, 0.12, 0.12, 0.7),
		Color(0.18, 0.18, 0.18, 0.0))


## Crea un emisor y lo devuelve para que quien lo necesite pueda apagarlo.
func _add_emitter(size: float, life: float, rise: float, from: Color,
		to: Color) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = 18
	particles.lifetime = life
	particles.emitting = true
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3.UP
	mat.spread = 25.0
	mat.initial_velocity_min = rise * 0.4
	mat.initial_velocity_max = rise
	mat.gravity = Vector3(0, 1.2 if size < 2.0 else 0.4, 0)
	mat.scale_min = size * 0.6
	mat.scale_max = size
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.5
	var ramp := Gradient.new()
	ramp.set_color(0, from)
	ramp.set_color(1, to)
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	mat.color_ramp = texture
	particles.process_material = mat
	ParticleFX.apply(particles, size)
	add_child(particles)
	return particles
