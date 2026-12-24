extends Node3D
## Camión de bomberos: apaga vehículos incendiados con un chorro de agua físico
## que empuja peatones y cuerpos cercanos. Avanza de forma cinemática hasta el
## siniestro, rocía cada pocos instantes y se retira al sofocarlo.
## Grupos: "emergency" y "fire_trucks".

const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

const SPEED := 15.0
const ARRIVE_DISTANCE := 7.0
const SPRAY_RADIUS := 4.0
const SPRAY_PUSH := 18.0
const GROUND_FIRE_TIME := 6.0  # un fuego de suelo nunca deja de arder: se riega y se va
const LEAVE_TIME := 4.0
const WHEEL_RADIUS := 0.55
const SPRAY_INTERVAL := 0.3

var _target = null
var _target_pos: Vector3 = Vector3.ZERO
var _has_target := false
var _target_is_vector := false
var _arrived := false
var _leaving := false
var _leave_timer := 0.0
var _spray_timer := 0.0
var _strobe_time := 0.0
var _nozzle: MeshInstance3D = null
var _jet: GPUParticles3D = null
var _red_light: OmniLight3D = null
var _white_light: OmniLight3D = null
var _red_material: StandardMaterial3D = null
var _white_material: StandardMaterial3D = null
var _glass_material: StandardMaterial3D = null
var _tire_material: StandardMaterial3D = null
var _metal_material: StandardMaterial3D = null

func _ready() -> void:
	add_to_group("emergency")
	add_to_group("fire_trucks")
	_make_materials()
	_build_body()
	_build_nozzle()
	_build_lights()

func _physics_process(delta: float) -> void:
	_update_strobe(delta)
	if _leaving:
		_leave_timer -= delta
		if _leave_timer <= 0.0:
			queue_free()
		return
	# El vehículo objetivo pudo liberarse o dejar de arder: nos retiramos.
	if not _is_target_valid():
		_begin_leave()
		return
	if not _target_is_vector and not _target_still_burning():
		_begin_leave()
		return
	if not _arrived:
		_move_toward_target(delta)
		return
	_spray_timer -= delta
	if _spray_timer <= 0.0:
		_spray_timer = SPRAY_INTERVAL
		spray_once()

## Acepta un vehículo incendiado o una posición Vector3 de fuego en el suelo.
func set_target(target) -> void:
	_target = target
	_target_is_vector = target is Vector3
	_has_target = _target_is_vector or (target != null \
		and is_instance_valid(target) and target is Node3D)
	if _has_target:
		_target_pos = target if _target_is_vector \
			else (target as Node3D).global_position

## Coloca el camión junto al siniestro y activa la llegada (pruebas).
func arrive_now() -> void:
	if _has_target:
		global_position = _target_pos + Vector3(0.0, 0.0, 4.0)
		var look_point := Vector3(_target_pos.x, global_position.y, _target_pos.z)
		if global_position.distance_to(look_point) > 0.1:
			look_at(look_point, Vector3.UP)
	_enter_arrival()

## Un pulso de agua: empuja los cuerpos de la esfera y sofoca al objetivo.
func spray_once() -> int:
	if _nozzle == null:
		return 0
	var nozzle_pos: Vector3 = _nozzle.global_position
	var sphere := SphereShape3D.new()
	sphere.radius = SPRAY_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), nozzle_pos)
	query.collision_mask = 1 | 2 | 4
	var results := get_world_3d().direct_space_state.intersect_shape(query, 32)
	var seen: Dictionary = {}
	var pushed := 0
	for result in results:
		var body = result.collider
		if not (body is RigidBody3D) and not (body is CharacterBody3D):
			continue
		if body == self or seen.has(body.get_instance_id()):
			continue
		seen[body.get_instance_id()] = true
		var away: Vector3 = body.global_position - nozzle_pos
		away.y = 0.0
		if away.length() < 0.1:
			away = -global_transform.basis.z
		var push: Vector3 = away.normalized() * SPRAY_PUSH + Vector3.UP * 3.0
		if body is RigidBody3D:
			body.apply_central_impulse(push * minf(body.mass, 250.0))  # más empuje cuenta como choque y destruye el coche
		else:
			body.velocity = push
		pushed += 1
		if not _target_is_vector and body == _target and is_instance_valid(body):
			_extinguish_target(body)
	return pushed

func is_arrived() -> bool:
	return _arrived
func water_active() -> bool:
	return _jet != null and _jet.emitting
func _is_target_valid() -> bool:
	if _target_is_vector:
		return _has_target
	return _has_target and is_instance_valid(_target) \
		and not _target.is_queued_for_deletion()
func _target_still_burning() -> bool:
	if _target_is_vector or not is_instance_valid(_target):
		return true
	var health = _target.get_node_or_null("VehicleHealth")
	if health != null and health.has_method("is_burning"):
		return health.is_burning()
	return true

func _extinguish_target(body) -> void:
	var health = body.get_node_or_null("VehicleHealth")
	if health == null or not health.has_method("is_burning") \
			or not health.is_burning():
		return
	health.extinguish()
	GlobalSignals.emit_vehicle_extinguished(body)

func _move_toward_target(delta: float) -> void:
	var to_target: Vector3 = _target_pos - global_position
	to_target.y = 0.0
	if to_target.length() <= ARRIVE_DISTANCE:
		_enter_arrival()
		return
	global_position += to_target.normalized() * SPEED * delta
	rotation.y = lerp_angle(rotation.y,
		atan2(-to_target.x, -to_target.z), delta * 4.0)

func _enter_arrival() -> void:
	if _arrived:
		return
	_arrived = true
	if _target_is_vector: get_tree().create_timer(GROUND_FIRE_TIME, false).timeout.connect(_begin_leave)
	if _jet != null:
		_jet.emitting = true
	_spray_timer = 0.0

func _begin_leave() -> void:
	if _leaving:
		return
	_leaving = true
	_leave_timer = LEAVE_TIME
	if _jet != null:
		_jet.emitting = false

func _update_strobe(delta: float) -> void:
	_strobe_time += delta
	var red_on := int(_strobe_time * 7.0) % 2 == 0
	_red_light.light_energy = 5.0 if red_on else 0.0
	_white_light.light_energy = 0.0 if red_on else 4.0

func _material(color: Color, roughness: float,
		metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

func _make_materials() -> void:
	_red_material = _material(Color(0.68, 0.04, 0.05), 0.4, 0.2)
	_white_material = _material(Color(0.88, 0.9, 0.92), 0.38)
	_glass_material = _material(Color(0.05, 0.08, 0.1), 0.14, 0.35)
	_tire_material = _material(Color(0.035, 0.035, 0.04), 0.92)
	_metal_material = _material(Color(0.62, 0.64, 0.67), 0.3, 0.8)

func _build_body() -> void:
	var boxes := [
		["Body", Vector3(2.4, 2.6, 7.0), Vector3(0.0, 1.5, 0.0), _red_material],
		["Stripe", Vector3(2.44, 0.24, 6.6), Vector3(0.0, 1.0, 0.0), _white_material],
		["RollDoor", Vector3(2.0, 1.8, 0.06), Vector3(0.0, 1.5, 3.52), _metal_material],
		["Windshield", Vector3(1.9, 0.7, 0.08), Vector3(0.0, 2.3, -3.52), _glass_material],
		["SideWindowLeft", Vector3(0.06, 0.65, 1.3), Vector3(1.21, 2.25, -2.4), _glass_material],
		["SideWindowRight", Vector3(0.06, 0.65, 1.3), Vector3(-1.21, 2.25, -2.4), _glass_material],
	]
	for spec in boxes:
		_add_box(self, spec[0], spec[1], spec[2], spec[3])
	# Escalera sobre el techo: dos largueros y siete peldaños.
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_add_box(self, "LadderRail%d" % i, Vector3(0.09, 0.09, 3.8),
			Vector3(side * 0.55, 3.0, 0.2), _metal_material)
	for i in 7:
		_add_box(self, "LadderRung%d" % i, Vector3(1.2, 0.07, 0.07),
			Vector3(0.0, 3.0, -1.5 + i * 0.55), _metal_material)
	# Depósito de agua y cuatro ruedas negras.
	_add_cylinder(self, "WaterTank", 0.6, 0.6, 1.9,
		Vector3(0.0, 3.05, 2.2), _metal_material, Vector3(0.0, 0.0, PI * 0.5))
	for side in [-1.0, 1.0]:
		for axle in [-2.35, 2.35]:
			var wheel := "Wheel%s%d" % ["L" if side < 0.0 else "R", int(axle)]
			_add_cylinder(self, wheel, WHEEL_RADIUS, WHEEL_RADIUS, 0.4,
				Vector3(side * 1.03, WHEEL_RADIUS, axle), _tire_material,
				Vector3(0.0, 0.0, PI * 0.5))

func _build_nozzle() -> void:
	_nozzle = _add_cylinder(self, "Nozzle", 0.16, 0.21, 0.55,
		Vector3(0.0, 1.4, -3.6), _metal_material,
		Vector3(PI * 0.5, 0.0, 0.0))
	_jet = GPUParticles3D.new()
	_jet.name = "WaterJet"
	_jet.amount = 90
	_jet.lifetime = 0.8
	_jet.emitting = false
	# La boquilla está girada para alinear el cilindro con Z: el chorro
	# compensa ese giro para salir hacia delante.
	_jet.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	var particle_material := ParticleProcessMaterial.new()
	particle_material.direction = Vector3(0.0, 0.22, -1.0).normalized()
	particle_material.spread = 11.0
	particle_material.initial_velocity_min = 10.0
	particle_material.initial_velocity_max = 16.0
	particle_material.gravity = Vector3(0.0, -12.0, 0.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.82, 1.0, 0.9))
	ramp.set_color(1, Color(0.3, 0.55, 1.0, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	particle_material.color_ramp = texture
	_jet.process_material = particle_material
	ParticleFX.apply(_jet, 0.22)
	_nozzle.add_child(_jet)

func _build_lights() -> void:
	_add_box(self, "RedBeacon", Vector3(0.4, 0.2, 0.3),
		Vector3(0.8, 3.0, -3.0), _red_material)
	_add_box(self, "WhiteBeacon", Vector3(0.4, 0.2, 0.3),
		Vector3(-0.8, 3.0, -3.0), _white_material)
	_red_light = _add_strobe("RedStrobe", Color(1.0, 0.12, 0.1),
		Vector3(0.8, 3.0, -3.0), 5.0)
	_white_light = _add_strobe("WhiteStrobe", Color(0.95, 0.97, 1.0),
		Vector3(-0.8, 3.0, -3.0), 0.0)

func _add_strobe(node_name: String, color: Color, position3: Vector3,
		energy: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 11.0
	light.shadow_enabled = false
	light.position = position3
	add_child(light)
	return light

func _add_box(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	parent.add_child(instance)
	return instance

func _add_cylinder(parent: Node3D, node_name: String, top_radius: float,
		bottom_radius: float, height: float, position3: Vector3,
		material: Material, rotation3: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 18
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	instance.rotation = rotation3
	parent.add_child(instance)
	return instance
