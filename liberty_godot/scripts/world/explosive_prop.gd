extends RigidBody3D
## Barril explosivo rojo o surtidor de gasolina destruible. Detona al recibir
## suficientes disparos o un choque fuerte y propaga una onda expansiva que
## puede encadenar otros explosivos cercanos.

const Explosion := preload("res://scripts/combat/explosion.gd")

const IMPACT_SPEED := 9.0

var kind := "barrel"
var health := 30.0

var _destroyed := false
var _explosion_radius := 6.5
var _explosion_damage := 140.0


func configure(new_kind: String) -> void:
	kind = new_kind
	if kind == "pump":
		health = 55.0
		_explosion_radius = 7.5
		_explosion_damage = 170.0
	else:
		health = 30.0
		_explosion_radius = 6.5
		_explosion_damage = 140.0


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


func is_destroyed() -> bool:
	return _destroyed


## Interfaz común con vehículos y peatones: los disparos llegan por DamageUtil.
func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	if _destroyed:
		return
	health -= amount
	if impulse.length() > 0.05:
		apply_central_impulse(impulse * mass * 0.08)
	if health <= 0.0:
		_destroyed = true
		call_deferred("_detonate")


## Detona de inmediato (pruebas y encadenamientos directos).
func detonate() -> void:
	if _destroyed:
		return
	_destroyed = true
	_detonate()


func _detonate() -> void:
	if not is_inside_tree():
		return
	Explosion.detonate(self, global_position, _explosion_radius,
		_explosion_damage, self)
	queue_free()


func _on_body_entered(body) -> void:
	if _destroyed or body == null:
		return
	var speed := linear_velocity.length()
	if body is RigidBody3D:
		speed = maxf(speed, (body as RigidBody3D).linear_velocity.length())
	if speed >= IMPACT_SPEED:
		take_damage(health)


func _build_barrel() -> void:
	mass = 40.0
	# Cuerpo del barril y banda amarilla de peligro.
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.62, 0.09, 0.07)
	red.roughness = 0.55
	red.metallic = 0.35
	_add_cylinder(0.32, 1.1, Vector3.ZERO, red)

	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.92, 0.72, 0.12)
	yellow.roughness = 0.5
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
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.78, 0.79, 0.8)
	body_material.roughness = 0.45
	body_material.metallic = 0.2
	_add_box(Vector3(0.72, 1.5, 0.5), Vector3(0.0, 0.1, 0.0), body_material)

	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = Color(0.16, 0.17, 0.18)
	base_material.roughness = 0.7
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
