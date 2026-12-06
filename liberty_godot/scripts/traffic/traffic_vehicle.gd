extends VehicleBody3D
## Vehículo civil autónomo con sensores frontales para navegación urbana.
## Grupo: "traffic". Se recicla al salir del área del jugador.

const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")
const VehicleMotion := preload("res://scripts/vehicle/vehicle_motion.gd")
const VehicleFX := preload("res://scripts/visual/vehicle_fx.gd")

const WHEEL_RADIUS := 0.33
const WHEELBASE := 2.60
const TRACK_WIDTH := 1.55
const MAX_STEER := 0.60
const STEER_RATE := 2.50
const STEER_FADE_SPEED := 55.0
const STEER_FADE_MIN := 0.35
const ENGINE_FORCE_FACTOR := 0.55
const MAX_ENGINE_FORCE := 7000.0
const MAX_BRAKE_FORCE := 5000.0
const BRAKE_FRONT_SHARE := 0.62
const REVERSE_FORCE := 2000.0
const REVERSE_SPEED_LIMIT := 4.0
const PARK_BRAKE := 800.0

## IA
const TARGET_SPEED := 14.0  # ~50 km/h
const SENSOR_RANGE := 18.0
const SENSOR_OFFSET := 2.2
const TURN_DISTANCE := 12.0
const PANIC_SPEED_MULT := 2.2
const PANIC_DURATION := 8.0
const RECYCLE_DISTANCE := 180.0
const INTERSECTION_STOP_TIME := 1.5

var controlled := false
var drivetrain = Drivetrain.new()
var reversing := false

var _steer := 0.0
var _throttle := 0.0
var _braking := false
var _handbrake := false
var _steer_input := 0.0

var _state := "drive"  # drive, stop_at_intersection, panic, reverse_maneuver
var _state_timer := 0.0
var _target_waypoint: Vector3 = Vector3.ZERO
var _current_lane := 0  # -1 left, 0 center, 1 right
var _panic_timer := 0.0
var _player_reference = null

@onready var _front_left: VehicleWheel3D = $WheelFrontLeft
@onready var _front_right: VehicleWheel3D = $WheelFrontRight
@onready var _rear_left: VehicleWheel3D = $WheelRearLeft
@onready var _rear_right: VehicleWheel3D = $WheelRearRight
@onready var _sensor_center: RayCast3D = $SensorCenter
@onready var _sensor_left: RayCast3D = $SensorLeft
@onready var _sensor_right: RayCast3D = $SensorRight
@onready var _tires: Array[MeshInstance3D] = [
	$WheelFrontLeft/Tire, $WheelFrontRight/Tire,
	$WheelRearLeft/Tire, $WheelRearRight/Tire
]


func _ready() -> void:
	_sensor_center.target_position = Vector3(0.0, 0.0, -SENSOR_RANGE)
	_sensor_left.target_position = Vector3(-1.2, 0.0, -SENSOR_RANGE * 0.7)
	_sensor_right.target_position = Vector3(1.2, 0.0, -SENSOR_RANGE * 0.7)
	_sensor_center.enabled = true
	_sensor_left.enabled = true
	_sensor_right.enabled = true
	add_to_group("traffic")
	_pick_random_waypoint()
	GlobalSignals.shots_fired.connect(_on_shots_fired)
	VehicleFX.attach(self)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player_reference):
		_player_reference = get_tree().get_first_node_in_group("player")
		if _player_reference == null:
			return

	var forward_speed := linear_velocity.dot(-global_transform.basis.z)
	drivetrain.update(_throttle, forward_speed, delta)
	_check_recycle()
	_update_state(delta)
	_execute_state(forward_speed, delta)
	_apply_steering(delta)
	VehicleMotion.spin_tires(_tires, forward_speed, WHEEL_RADIUS, delta)


func _check_recycle() -> void:
	if _player_reference == null:
		return
	if global_position.distance_to(_player_reference.global_position) > RECYCLE_DISTANCE:
		_recycle()


func _recycle() -> void:
	_pick_random_waypoint()
	var spawn_pos := _find_spawn_near_waypoint()
	if spawn_pos != Vector3.ZERO:
		global_position = spawn_pos
		global_rotation = Vector3(0.0, randf_range(-PI, PI), 0.0)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_state = "drive"
		_panic_timer = 0.0
		_throttle = 0.0
		_braking = false
	else:
		queue_free()


func _find_spawn_near_waypoint() -> Vector3:
	for i in 8:
		var angle := randf_range(-PI, PI)
		var dist := randf_range(30.0, 60.0)
		var pos := _target_waypoint + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var space_state = get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			return result.position + Vector3(0, 1.0, 0)
	return Vector3.ZERO


func _pick_random_waypoint() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position) + Time.get_ticks_msec()
	var col := rng.randi_range(0, 3)
	var row := rng.randi_range(0, 2)
	_target_waypoint = Vector3(-75.0 + col * 50.0, 0.5, -50.0 + row * 50.0)


func _update_state(delta: float) -> void:
	_state_timer += delta

	# Detectar pánico por disparos/choques cercanos
	if _panic_timer > 0.0:
		_panic_timer -= delta
		if _state != "panic":
			_state = "panic"
			_state_timer = 0.0
	elif _state == "panic":
		_state = "drive"
		_state_timer = 0.0
		_pick_random_waypoint()

	# Sensores frontales
	var center_hit := _sensor_center.is_colliding()
	var left_hit := _sensor_left.is_colliding()
	var right_hit := _sensor_right.is_colliding()

	if center_hit:
		var collider = _sensor_center.get_collider()
		if collider and collider.is_in_group("player"):
			_braking = true
			_throttle = 0.0
			return
		if collider and (collider.is_in_group("traffic") or collider.is_in_group("vehicles")):
			_braking = true
			_throttle = 0.0
			return

	# Detectar intersección próxima
	var at_intersection := _near_intersection()
	if at_intersection and _state == "drive" and _state_timer > 3.0:
		_state = "stop_at_intersection"
		_state_timer = 0.0
		_braking = true
		_throttle = 0.0


func _execute_state(forward_speed: float, delta: float) -> void:
	match _state:
		"drive":
			_drive_normal(forward_speed, delta)
		"stop_at_intersection":
			_stop_at_intersection(delta)
		"panic":
			_drive_panic(forward_speed, delta)
		"reverse_maneuver":
			_reverse_maneuver(forward_speed, delta)


func _drive_normal(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	reversing = false
	var brake_force := 0.0

	if _braking and forward_speed > 0.6:
		brake_force = MAX_BRAKE_FORCE
	elif _braking:
		reversing = forward_speed > -REVERSE_SPEED_LIMIT
		if reversing:
			engine_force = REVERSE_FORCE
		else:
			brake_force = PARK_BRAKE
	else:
		var speed_error := TARGET_SPEED - forward_speed
		_throttle = clampf(speed_error * 0.08, 0.0, 1.0)
		if _throttle > 0.0:
			# Jolt empuja +Z con fuerza positiva; se niega para avanzar hacia -Z.
			engine_force = -VehicleMotion.engine_force(drivetrain, WHEEL_RADIUS,
				ENGINE_FORCE_FACTOR, MAX_ENGINE_FORCE)
		elif absf(forward_speed) < 1.0:
			brake_force = PARK_BRAKE

	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right,
			brake_force, BRAKE_FRONT_SHARE)
	_steer_toward_waypoint()


func _drive_panic(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	reversing = false
	var brake_force := 0.0

	# Conducción errática a alta velocidad
	var panic_speed := TARGET_SPEED * PANIC_SPEED_MULT
	var speed_error := panic_speed - forward_speed
	_throttle = clampf(speed_error * 0.12, 0.7, 1.0)
	engine_force = -VehicleMotion.engine_force(drivetrain, WHEEL_RADIUS,
		ENGINE_FORCE_FACTOR, MAX_ENGINE_FORCE)

	# Dirección errática
	var jitter := sin(_state_timer * 15.0) * 0.4
	_steer_input = clampf(_steer_input + jitter * delta * 3.0, -1.0, 1.0)

	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right,
			brake_force, BRAKE_FRONT_SHARE)


func _stop_at_intersection(delta: float) -> void:
	_braking = true
	_throttle = 0.0
	if _state_timer >= INTERSECTION_STOP_TIME:
		_braking = false
		_state = "drive"
		_state_timer = 0.0
		_pick_random_waypoint()


func _reverse_maneuver(forward_speed: float, delta: float) -> void:
	# Maniobra simple de retroceso para salir de atascos
	reversing = true
	engine_force = REVERSE_FORCE
	if _state_timer > 2.0:
		_state = "drive"
		_state_timer = 0.0


func _near_intersection() -> bool:
	# Detectar si estamos cerca del centro de una intersección
	var street_x_positions = [-100.0, -50.0, 0.0, 50.0, 100.0]
	var street_z_positions = [-75.0, -25.0, 25.0, 75.0]
	for sx in street_x_positions:
		for sz in street_z_positions:
			if absf(global_position.x - sx) < TURN_DISTANCE and absf(global_position.z - sz) < TURN_DISTANCE:
				return true
	return false


func _steer_toward_waypoint() -> void:
	var to_target := (_target_waypoint - global_position).normalized()
	var forward := -global_transform.basis.z
	var angle := atan2(to_target.x, to_target.z) - atan2(forward.x, forward.z)
	angle = wrapf(angle, -PI, PI)
	_steer_input = clampf(angle / MAX_STEER, -1.0, 1.0)


func _apply_steering(delta: float) -> void:
	var speed := linear_velocity.dot(-global_transform.basis.z)
	var fade := VehicleMotion.steer_fade(speed, STEER_FADE_SPEED, STEER_FADE_MIN)
	_steer = move_toward(_steer, _steer_input * MAX_STEER * fade, STEER_RATE * delta)
	VehicleMotion.apply_ackermann(_front_left, _front_right, _steer, WHEELBASE, TRACK_WIDTH)


func trigger_panic() -> void:
	_panic_timer = PANIC_DURATION


func _on_shots_fired(shot_position: Vector3, _weapon_type: int) -> void:
	if global_position.distance_to(shot_position) < 40.0:
		trigger_panic()


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	# El daño real lo gestiona VehicleHealth; aquí solo reacciona al pánico.
	trigger_panic()