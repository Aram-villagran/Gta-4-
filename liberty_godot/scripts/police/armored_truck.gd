extends VehicleBody3D
## Blindado policial de alta masa: persigue al jugador, embiste con su frontal
## y lanza cohetes de área. Grupos: "police", "police_armored" y "vehicles".
const MASS := 9000.0
const RAM_SPEED := 22.0
const ROCKET_COOLDOWN := 4.0
const ROCKET_DAMAGE := 90.0
const ROCKET_RADIUS := 6.0
const ROCKET_SPEED := 40.0
const ROCKET_SCENE := "res://scenes/combat/rocket_projectile.tscn"
const ROCKET_MOUNT := Vector3(0.0, 1.7, -3.6)
const ENGINE_FORCE := 12000.0
const STEER_LIMIT := 0.6
const CLOSE_RANGE := 6.0
const ROCKET_RANGE := 45.0
const BRAKE_FORCE := 9000.0
const WHEEL_RADIUS := 0.5
const WHEEL_REST := 0.35
const SUSPENSION_STIFFNESS := 45.0
const SUSPENSION_MAX_FORCE := 60000.0
const STROBE_INTERVAL := 0.18
const RAY_MASK := 1
const HULL_COLOR := Color(0.16, 0.17, 0.19, 1.0)
const PLATE_COLOR := Color(0.3, 0.31, 0.33, 1.0)
const GLASS_COLOR := Color(0.02, 0.03, 0.05, 1.0)
const TIRE_COLOR := Color(0.03, 0.03, 0.035, 1.0)

var _front_left: VehicleWheel3D = null
var _front_right: VehicleWheel3D = null
var _rear_left: VehicleWheel3D = null
var _rear_right: VehicleWheel3D = null
var _strobe_red: OmniLight3D = null
var _strobe_blue: OmniLight3D = null
var _rocket_timer := ROCKET_COOLDOWN
var _strobe_timer := 0.0
var _red_on := true


func _ready() -> void:
	add_to_group("police")
	add_to_group("police_armored")
	add_to_group("vehicles")
	collision_layer = 3
	collision_mask = 3
	mass = MASS
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.1, 0.0)
	_build_chassis()
	_build_wheels()
	_build_strobes()


func _physics_process(delta: float) -> void:
	_update_strobe(delta)
	var player = get_tree().get_first_node_in_group("player")
	if player == null or GlobalSignals.is_player_dead:
		_stop()
		return

	var offset: Vector3 = player.global_position - global_position
	var distance := offset.length()
	_steer_toward(offset)
	_drive(distance)

	_rocket_timer = maxf(_rocket_timer - delta, 0.0)
	if _rocket_timer <= 0.0 and distance <= ROCKET_RANGE and _has_line_of_sight(player):
		fire_rocket()
		_rocket_timer = ROCKET_COOLDOWN


## Lanza un cohete desde el frontal hacia la posición actual del jugador.
func fire_rocket() -> Node:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return null
	var scene = load(ROCKET_SCENE)
	if scene == null:
		return null
	var rocket = scene.instantiate()
	if rocket == null:
		return null
	# Primero al árbol: initialize lee global_transform para su velocidad inicial.
	get_tree().root.add_child(rocket)
	rocket.global_position = global_transform * ROCKET_MOUNT
	rocket.initialize(ROCKET_DAMAGE, ROCKET_RADIUS, ROCKET_SPEED, null, self)
	var direction: Vector3 = (player.global_position + Vector3.UP * 1.0
		- rocket.global_position).normalized()
	rocket.linear_velocity = direction * ROCKET_SPEED
	rocket.add_to_group("police_rockets")
	return rocket


func mass_kg() -> float:
	return mass


func distance_to_player() -> float:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return INF
	return global_position.distance_to(player.global_position)


func is_armed() -> bool:
	return true


func _drive(distance: float) -> void:
	if distance <= CLOSE_RANGE:
		engine_force = 0.0
		_set_brakes(BRAKE_FORCE)
		return
	if linear_velocity.length() >= RAM_SPEED:
		engine_force = 0.0
		_set_brakes(0.0)
		return
	# Jolt empuja +Z con fuerza positiva. Se niega para embestir con el frontal.
	engine_force = -ENGINE_FORCE
	_set_brakes(0.0)


func _steer_toward(offset: Vector3) -> void:
	var flat := Vector3(offset.x, 0.0, offset.z)
	if flat.length_squared() < 0.04:
		return
	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		return
	var angle := forward.normalized().signed_angle_to(flat.normalized(), Vector3.UP)
	var steer := clampf(angle, -STEER_LIMIT, STEER_LIMIT)
	_front_left.steering = steer
	_front_right.steering = steer


func _stop() -> void:
	engine_force = 0.0
	_set_brakes(BRAKE_FORCE)
	_front_left.steering = 0.0
	_front_right.steering = 0.0


func _set_brakes(force: float) -> void:
	_front_left.brake = force
	_front_right.brake = force
	_rear_left.brake = force
	_rear_right.brake = force


func _has_line_of_sight(player) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.7,
		player.global_position, RAY_MASK)
	query.exclude = [get_rid()]
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return not result.is_empty() and result.get("collider") == player


func _update_strobe(delta: float) -> void:
	_strobe_timer += delta
	if _strobe_timer < STROBE_INTERVAL:
		return
	_strobe_timer = 0.0
	_red_on = not _red_on
	_strobe_red.visible = _red_on
	_strobe_blue.visible = not _red_on


func _build_chassis() -> void:
	var hull := _material(HULL_COLOR, 0.55, 0.45)
	var plate := _material(PLATE_COLOR, 0.7, 0.35)
	var glass := _material(GLASS_COLOR, 0.35, 0.12)

	_add_box(Vector3(2.6, 2.2, 6.5), Vector3(0.0, 0.55, 0.0), hull, "Chassis")
	_add_box(Vector3(2.7, 0.9, 0.45), Vector3(0.0, 0.05, -3.45), plate, "RamPlate")
	_add_box(Vector3(1.9, 0.65, 0.14), Vector3(0.0, 1.15, -3.2), glass, "Windshield")
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		_add_box(Vector3(0.1, 0.55, 1.7), Vector3(1.27 * side, 1.2, -1.6), glass,
			"Window" + suffix)
		_add_box(Vector3(0.3, 0.4, 0.3), Vector3(1.2 * side, 1.85, -1.7), plate,
			"Mirror" + suffix)

	var shape := BoxShape3D.new()
	shape.size = Vector3(2.5, 1.9, 6.3)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	collision.position = Vector3(0.0, 0.55, 0.0)
	add_child(collision)

	var turret := CylinderMesh.new()
	turret.top_radius = 0.8
	turret.bottom_radius = 0.95
	turret.height = 0.5
	turret.radial_segments = 20
	turret.material = plate
	var turret_instance := MeshInstance3D.new()
	turret_instance.name = "Turret"
	turret_instance.mesh = turret
	turret_instance.position = Vector3(0.0, 1.9, 0.3)
	add_child(turret_instance)
	_add_box(Vector3(0.18, 0.18, 1.7), Vector3(0.0, 2.0, -0.55), hull, "Barrel")


func _build_wheels() -> void:
	var tire_material := _material(TIRE_COLOR, 0.1, 0.92)
	var specs := [
		["WheelFrontLeft", -1.0, -2.2, true, false],
		["WheelFrontRight", 1.0, -2.2, true, false],
		["WheelRearLeft", -1.0, 2.2, false, true],
		["WheelRearRight", 1.0, 2.2, false, true],
	]
	for spec in specs:
		var wheel := VehicleWheel3D.new()
		wheel.name = spec[0]
		wheel.position = Vector3(1.15 * float(spec[1]), -0.5, float(spec[2]))
		wheel.wheel_radius = WHEEL_RADIUS
		wheel.wheel_rest_length = WHEEL_REST
		wheel.suspension_travel = 0.3
		wheel.suspension_stiffness = SUSPENSION_STIFFNESS
		wheel.suspension_max_force = SUSPENSION_MAX_FORCE
		wheel.damping_compression = 0.35
		wheel.damping_relaxation = 0.45
		wheel.wheel_friction_slip = 1.15
		wheel.use_as_steering = spec[3]
		wheel.use_as_traction = spec[4]
		add_child(wheel)
		wheel.add_child(_make_tire(tire_material))

	_front_left = get_node("WheelFrontLeft") as VehicleWheel3D
	_front_right = get_node("WheelFrontRight") as VehicleWheel3D
	_rear_left = get_node("WheelRearLeft") as VehicleWheel3D
	_rear_right = get_node("WheelRearRight") as VehicleWheel3D


func _make_tire(tire_material: Material) -> MeshInstance3D:
	var tire := CylinderMesh.new()
	tire.top_radius = WHEEL_RADIUS
	tire.bottom_radius = WHEEL_RADIUS
	tire.height = 0.42
	tire.radial_segments = 20
	tire.material = tire_material
	var tire_instance := MeshInstance3D.new()
	tire_instance.name = "Tire"
	tire_instance.mesh = tire
	tire_instance.position = Vector3(0.0, -WHEEL_REST, 0.0)
	tire_instance.rotation = Vector3(0.0, 0.0, PI * 0.5)
	return tire_instance


func _build_strobes() -> void:
	_strobe_red = _make_strobe(Color(1.0, 0.12, 0.08, 1.0), Vector3(-0.7, 1.75, -1.8))
	_strobe_red.name = "StrobeRed"
	_strobe_blue = _make_strobe(Color(0.18, 0.38, 1.0, 1.0), Vector3(0.7, 1.75, -1.8))
	_strobe_blue.name = "StrobeBlue"


func _make_strobe(color: Color, offset: Vector3) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 11.0
	light.shadow_enabled = false
	light.position = offset
	add_child(light)

	var material := _material(color, 0.2, 0.3)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.5, 0.12, 0.2)
	mesh.material = material
	var bulb := MeshInstance3D.new()
	bulb.mesh = mesh
	light.add_child(bulb)
	return light


func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _add_box(size: Vector3, offset: Vector3, material: Material,
		node_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)
	return instance
