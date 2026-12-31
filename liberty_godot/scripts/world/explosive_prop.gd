extends RigidBody3D
## Barril explosivo rojo o surtidor de gasolina destruible. Un choque fuerte o
## suficientes disparos arman un aviso de 0,30 s y después detona con onda
## expansiva, fuego en el suelo y cadena hacia los explosivos cercanos.

const Explosion := preload("res://scripts/combat/explosion.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

## Choques: hasta 28 km/h solo empuje, 28-55 km/h resta media salud por golpe,
## por encima de 55 km/h arma la explosión. Así un roce menor no inutiliza el
## coche y hacen falta dos impactos por encima de 28 km/h para armarlo.
const LIGHT_KMH := 28.0
const HARD_KMH := 55.0
const WARN_TIME := 0.30
const CHAIN_RADIUS := 6.5
const CHAIN_STAGGER := 0.20
const MAX_ACTIVE := 6
## Detona un explosivo cercano al estallar otro.
const CORE_RADIUS := 2.0
const VEHICLE_PUSH := 8.0
const FIRE_RADIUS := 2.0

## Explosiones en aviso o estallando ahora mismo, y las que esperan turno.
static var _active := 0
static var _queue: Array = []

var kind := "barrel"
var health := 30.0
var max_health := 30.0

var _radius := 8.0
var _damage := 160.0
var _edge_damage := 35.0
var _destroyed := false
var _armed := false
var _claimed := false
var _from_player := false
var _warn_delay := WARN_TIME
var _warn_remaining := 0.0
var _claim_frame := -1


## Explosiones activas ahora mismo (tope MAX_ACTIVE para proteger los FPS).
static func active_count() -> int:
	return _active


func configure(new_kind: String) -> void:
	kind = new_kind
	var pump := kind == "pump"
	max_health = 55.0 if pump else 30.0
	health = max_health
	_radius = 9.0 if pump else 8.0
	_damage = 190.0 if pump else 160.0
	_edge_damage = 65.0 if pump else 35.0


func _ready() -> void:
	add_to_group("explosives")
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = 0.4
	angular_damp = 0.6
	body_entered.connect(_on_body_entered)
	if kind == "pump":
		_build_pump()
	else:
		_build_barrel()


func _exit_tree() -> void:
	if _claimed:
		_active -= 1
		_claimed = false
	_queue.erase(self)


func is_destroyed() -> bool:
	return _destroyed


func is_armed() -> bool:
	return _armed


## Aviso de 0,30 s antes de estallar, si ya hay 6 activas, espera en cola.
func arm(delay: float = WARN_TIME) -> void:
	if _destroyed or _armed:
		return
	_armed = true
	_warn_delay = delay
	if _active < MAX_ACTIVE and _queue.is_empty():
		_claim()
	else:
		_queue.append(self)


func _claim() -> void:
	_claimed = true
	_active += 1
	# Cuenta atrás por delta desde la reclamación: un tirón de fotograma
	# alarga el aviso, nunca lo acorta ni comprime el desfase de la cadena.
	# El delta del fotograma en que se reclama es tiempo anterior: no descuenta.
	_warn_remaining = _warn_delay
	_claim_frame = Engine.get_process_frames()
	if DisplayServer.get_name() != "headless":
		_spawn_warning()
	SfxManager.play_hiss(global_position)


func _process(delta: float) -> void:
	if not _armed or _destroyed or Engine.get_process_frames() == _claim_frame:
		return
	if not _claimed:
		if not _queue.is_empty() and _queue[0] == self and _active < MAX_ACTIVE:
			_queue.pop_front()
			_claim()
		return
	_warn_remaining -= delta
	if _warn_remaining <= 0.0:
		_explode()


## Interfaz común con vehículos y peatones: los disparos llegan por DamageUtil.
func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO,
		from_player: bool = false) -> void:
	if _destroyed:
		return
	_from_player = _from_player or from_player
	health -= amount
	if impulse.length() > 0.05:
		apply_central_impulse(impulse * mass * 0.08)
	if health <= 0.0:
		arm()


## Detona de inmediato (uso directo en pruebas y encadenamientos forzados).
func detonate() -> void:
	if _destroyed:
		return
	_explode()


func _explode() -> void:
	if _destroyed:
		return
	_destroyed = true
	if _claimed:
		_active -= 1
		_claimed = false
	_queue.erase(self)
	if is_inside_tree():
		_chain()
		Explosion.detonate(self, global_position, _radius, _damage, self, {
			"edge_damage": _edge_damage,
			"core_radius": CORE_RADIUS,
			"vehicle_push": VEHICLE_PUSH,
			"body_push": true,
			"fire_radius": FIRE_RADIUS,
			"from_player": _from_player,
		})
	queue_free()


## Los explosivos a 6,5 m o menos arman su aviso con 0,20 s de desfase.
func _chain() -> void:
	for other in get_tree().get_nodes_in_group("explosives"):
		if other == self or not is_instance_valid(other):
			continue
		if other.global_position.distance_to(global_position) <= CHAIN_RADIUS:
			other.arm(CHAIN_STAGGER)


func _on_body_entered(body) -> void:
	if _destroyed or _armed or body == null:
		return
	# Solo los vehículos cuentan como choque, a pie o de roce solo hay empuje físico.
	if not body.is_in_group("vehicles"):
		return
	var kmh := _relative_speed(body) * 3.6
	if kmh < LIGHT_KMH:
		return
	if kmh <= HARD_KMH:
		take_damage(max_health * 0.5)
	else:
		arm()


func _relative_speed(body) -> float:
	var other := Vector3.ZERO
	if body is RigidBody3D:
		other = (body as RigidBody3D).linear_velocity
	elif body is CharacterBody3D:
		other = (body as CharacterBody3D).velocity
	return (other - linear_velocity).length()


## Chispas y humo oscuro durante el aviso, en headless no se crean.
func _spawn_warning() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "Warning"
	particles.one_shot = true
	particles.lifetime = WARN_TIME
	particles.explosiveness = 0.4
	particles.amount = 14
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3.UP
	mat.spread = 60.0
	mat.initial_velocity_min = 1.5
	mat.initial_velocity_max = 3.5
	mat.gravity = Vector3(0, 2.0, 0)
	mat.scale_min = 0.08
	mat.scale_max = 0.22
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.2, 1.0))
	ramp.set_color(1, Color(0.12, 0.12, 0.12, 0.0))
	ramp.add_point(0.4, Color(0.9, 0.3, 0.05, 0.9))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	mat.color_ramp = texture
	particles.process_material = mat
	ParticleFX.apply(particles, 0.16)
	add_child(particles)
	particles.emitting = true


func _build_barrel() -> void:
	mass = 40.0
	# Cuerpo y banda de peligro: el barril es RigidBody, así que usa UV de malla.
	var red := PbrMaterials.metal_uv(1.5).duplicate() as StandardMaterial3D
	red.albedo_color = Color(0.62, 0.09, 0.07)
	_add_cylinder(0.32, 1.1, Vector3.ZERO, red)

	var yellow := PbrMaterials.metal_uv(1.5).duplicate() as StandardMaterial3D
	yellow.albedo_color = Color(0.92, 0.72, 0.12)
	yellow.emission_enabled = true
	yellow.emission = Color(1.0, 0.62, 0.1)
	yellow.emission_energy_multiplier = 0.35
	_add_cylinder(0.335, 0.16, Vector3(0.0, 0.16, 0.0), yellow)

	var shape := CylinderShape3D.new()
	shape.radius = 0.32
	shape.height = 1.1
	_add_collision(shape)


func _build_pump() -> void:
	mass = 130.0
	# Surtidor móvil: cuerpo y base con UV de malla, la pantalla sigue emisiva.
	var body_material := PbrMaterials.metal_uv(1.5).duplicate() as StandardMaterial3D
	body_material.albedo_color = Color(0.78, 0.79, 0.8)
	_add_box(Vector3(0.72, 1.5, 0.5), Vector3(0.0, 0.1, 0.0), body_material)

	var base_material := PbrMaterials.metal_uv(1.5).duplicate() as StandardMaterial3D
	base_material.albedo_color = Color(0.16, 0.17, 0.18)
	_add_box(Vector3(0.9, 0.18, 0.62), Vector3(0.0, -0.75, 0.0), base_material)

	var screen := StandardMaterial3D.new()
	screen.albedo_color = Color(0.05, 0.12, 0.08)
	screen.emission_enabled = true
	screen.emission = Color(0.25, 1.0, 0.45)
	screen.emission_energy_multiplier = 1.6
	screen.roughness = 0.2
	_add_box(Vector3(0.42, 0.3, 0.04), Vector3(0.0, 0.44, 0.27), screen)
	if DayNight != null:
		DayNight.register_emissive(screen, 1.6)

	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 1.7, 0.62)
	_add_collision(shape)


func _add_box(size: Vector3, position3: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position3
	add_child(instance)


func _add_cylinder(radius: float, height: float, position3: Vector3,
		material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position3
	add_child(instance)


func _add_collision(shape: Shape3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
