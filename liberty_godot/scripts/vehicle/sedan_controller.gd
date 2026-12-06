extends VehicleBody3D
## Sedán de 1400 kg con tracción trasera. Puerto de VehicleConfig,
## vehicle_controller.cpp y drivetrain.cpp a un VehicleBody3D de Godot 4:
## misma masa, batalla, vía y geometría de ruedas; dirección Ackermann con
## recorte por velocidad y control de tracción sobre las ruedas traseras.

const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")

const WHEEL_RADIUS := 0.33
const WHEELBASE := 2.60
const TRACK_WIDTH := 1.55
const MAX_STEER := 0.60
const STEER_RATE := 2.80
const STEER_FADE_SPEED := 55.0
const STEER_FADE_MIN := 0.35
## Godot reparte engine_force por rueda tractora; el factor ajusta la escala
## respecto a la fuerza física (par de rueda dividido por el radio).
const ENGINE_FORCE_FACTOR := 0.65
const MAX_ENGINE_FORCE := 9000.0
const MAX_BRAKE_FORCE := 5600.0
const BRAKE_FRONT_SHARE := 0.62
const REVERSE_FORCE := 3000.0
const REVERSE_SPEED_LIMIT := 8.0
const PARK_BRAKE := 900.0

var controlled := false
var drivetrain = Drivetrain.new()
var reversing := false

var _steer := 0.0
var _throttle := 0.0
var _braking := false
var _handbrake := false
var _steer_input := 0.0
var _override := false

@onready var _front_left: VehicleWheel3D = $WheelFrontLeft
@onready var _front_right: VehicleWheel3D = $WheelFrontRight
@onready var _rear_left: VehicleWheel3D = $WheelRearLeft
@onready var _rear_right: VehicleWheel3D = $WheelRearRight
@onready var _tires: Array[MeshInstance3D] = [
	$WheelFrontLeft/Tire,
	$WheelFrontRight/Tire,
	$WheelRearLeft/Tire,
	$WheelRearRight/Tire,
]


func _physics_process(delta: float) -> void:
	var forward_speed := linear_velocity.dot(-global_transform.basis.z)
	_read_inputs()
	drivetrain.update(_throttle, forward_speed, delta)

	if not controlled:
		engine_force = 0.0
		reversing = false
		_apply_brakes(PARK_BRAKE)
		_steer = move_toward(_steer, 0.0, STEER_RATE * delta)
		_apply_ackermann(_steer)
		return

	_drive(forward_speed, delta)
	_spin_tires(forward_speed, delta)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


## Entrada programática para pruebas y, más adelante, para el tráfico con IA.
func set_input_override(throttle: float, braking: bool, steer: float) -> void:
	_override = true
	_throttle = clampf(throttle, 0.0, 1.0)
	_braking = braking
	_handbrake = false
	_steer_input = clampf(steer, -1.0, 1.0)


func clear_input_override() -> void:
	_override = false


func _read_inputs() -> void:
	if _override:
		return
	_throttle = 1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0
	_braking = Input.is_physical_key_pressed(KEY_S)
	_handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	_steer_input = 0.0
	if Input.is_physical_key_pressed(KEY_A):
		_steer_input += 1.0
	if Input.is_physical_key_pressed(KEY_D):
		_steer_input -= 1.0


func _drive(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	reversing = false
	var brake_force := 0.0

	if _handbrake:
		brake_force = MAX_BRAKE_FORCE
	## forward_speed = velocidad en dirección -Z (hacia adelante).
	## Negativo = avanza, Positivo = retrocede.
	elif _braking and forward_speed < -0.6:
		brake_force = MAX_BRAKE_FORCE
	elif _braking:
		reversing = forward_speed > -REVERSE_SPEED_LIMIT
		if reversing:
			var rev_speed_limit: float = REVERSE_SPEED_LIMIT
			if forward_speed < rev_speed_limit:
				engine_force = -REVERSE_FORCE
			else:
				engine_force = 0.0
		else:
			brake_force = PARK_BRAKE
	elif _throttle > 0.0:
		engine_force = _engine_force()
	elif absf(forward_speed) < 1.0:
		brake_force = PARK_BRAKE

	_apply_brakes(brake_force)
	var fade := clampf(1.0 - absf(forward_speed) / STEER_FADE_SPEED, STEER_FADE_MIN, 1.0)
	_steer = move_toward(_steer, _steer_input * MAX_STEER * fade, STEER_RATE * delta)
	_apply_ackermann(_steer)


## Reparte el freno por rueda con bias delantero (0,62) como el modelo original.
func _apply_brakes(force: float) -> void:
	brake = 0.0
	var front := force * BRAKE_FRONT_SHARE * 0.5
	var rear := force * (1.0 - BRAKE_FRONT_SHARE) * 0.5
	_front_left.brake = front
	_front_right.brake = front
	_rear_left.brake = rear
	_rear_right.brake = rear


func _engine_force() -> float:
	var force: float = drivetrain.wheel_torque / (WHEEL_RADIUS * 2.0) * ENGINE_FORCE_FACTOR
	return clampf(force, 0.0, MAX_ENGINE_FORCE)


func _apply_ackermann(angle: float) -> void:
	if absf(angle) < 0.001:
		_front_left.steering = 0.0
		_front_right.steering = 0.0
		return
	var radius := WHEELBASE / tan(absf(angle))
	var inner := atan(WHEELBASE / maxf(radius - TRACK_WIDTH * 0.5, 0.5))
	var outer := atan(WHEELBASE / (radius + TRACK_WIDTH * 0.5))
	if angle > 0.0:
		_front_left.steering = inner
		_front_right.steering = outer
	else:
		_front_left.steering = -outer
		_front_right.steering = -inner


func _spin_tires(forward_speed: float, delta: float) -> void:
	var spin := forward_speed / WHEEL_RADIUS * delta
	for tire in _tires:
		tire.rotate_object_local(Vector3.UP, spin)
