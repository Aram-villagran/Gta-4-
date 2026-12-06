extends VehicleBody3D
## Patrulla policial: persigue al jugador, intenta maniobra PIT y despliega
## oficiales a pie cuando el jugador baja del vehículo.

const VehicleMotion := preload("res://scripts/vehicle/vehicle_motion.gd")
const VehicleFX := preload("res://scripts/visual/vehicle_fx.gd")
const PursuitPath := preload("res://scripts/police/pursuit_path.gd")
const WHEEL_RADIUS := 0.33
const WHEELBASE := 2.60
const TRACK_WIDTH := 1.55
const MAX_STEER := 0.62
const STEER_RATE := 3.0
const STEER_FADE_SPEED := 60.0
const STEER_FADE_MIN := 0.4
const ENGINE_FORCE_FACTOR := 0.7
const MAX_ENGINE_FORCE := 9000.0
const MAX_BRAKE_FORCE := 300.0
const BRAKE_FRONT_SHARE := 0.62
const REVERSE_FORCE := 2500.0
const REVERSE_SPEED_LIMIT := 5.0
const PARK_BRAKE := 900.0

const CHASE_SPEED := 24.0  # ~86 km/h
const PIT_RANGE := 14.0
const DEPLOY_RANGE := 20.0
const DEPLOY_COOLDOWN := 12.0
const SAFE_PATROL_SPEED := 12.0
## Más lejos que esto se sigue el callejero en vez de ir en línea recta.
const PURSUIT_RANGE := 26.0

var _steer := 0.0
var _steer_input := 0.0
var _throttle := 0.0
var _braking := false
var _player_ref = null
var _deploy_timer := 0.0
var _officers_deployed := 0
var _max_officers := 2
var _override := false
var _aim_point: Vector3 = Vector3.ZERO

@onready var _front_left: VehicleWheel3D = $WheelFrontLeft
@onready var _front_right: VehicleWheel3D = $WheelFrontRight
@onready var _rear_left: VehicleWheel3D = $WheelRearLeft
@onready var _rear_right: VehicleWheel3D = $WheelRearRight
@onready var _tires: Array[MeshInstance3D] = [
	$WheelFrontLeft/Tire, $WheelFrontRight/Tire,
	$WheelRearLeft/Tire, $WheelRearRight/Tire
]


func _ready() -> void:
	add_to_group("police")
	add_to_group("vehicles")
	VehicleFX.attach(self)


func _physics_process(delta: float) -> void:
	if _override:
		var manual_speed := linear_velocity.dot(-global_transform.basis.z)
		_drive(manual_speed, delta)
		_apply_steering(delta)
		VehicleMotion.spin_tires(_tires, manual_speed, WHEEL_RADIUS, delta)
		return
	if not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player")
		if _player_ref == null:
			return

	_deploy_timer = maxf(_deploy_timer - delta, 0.0)
	var forward_speed := linear_velocity.dot(-global_transform.basis.z)
	_update_ai(forward_speed, delta)
	_drive(forward_speed, delta)
	_apply_steering(delta)
	VehicleMotion.spin_tires(_tires, forward_speed, WHEEL_RADIUS, delta)


func _update_ai(forward_speed: float, _delta: float) -> void:
	var to_player: Vector3 = _player_ref.global_position - global_position
	var dist: float = to_player.length()
	var player_in_vehicle: bool = not _player_ref.visible
	_braking = false

	# Si el jugador está en un vehículo, perseguir; si está a pie, acercarse y desplegar
	var target_speed := CHASE_SPEED if WantedManager.stars > 0 else SAFE_PATROL_SPEED

	# Maniobra PIT: embestir el lateral trasero del vehículo del jugador
	if dist < PIT_RANGE and player_in_vehicle:
		target_speed = CHASE_SPEED * 1.2

	_throttle = clampf((target_speed - forward_speed) * 0.1, 0.0, 1.0)

	# Desplegar oficiales si el jugador está a pie y estamos cerca
	if dist < DEPLOY_RANGE and _deploy_timer <= 0.0 and _officers_deployed < _max_officers:
		if not player_in_vehicle:
			_deploy_officers()
			_deploy_timer = DEPLOY_COOLDOWN

	# Dirección: al jugador, a su aleta trasera si toca embestir o, de lejos,
	# a la siguiente esquina del callejero para no cruzar manzanas.
	var aim_point: Vector3 = _player_ref.global_position
	if dist < PIT_RANGE and player_in_vehicle:
		var side: Vector3 = _player_ref.global_transform.basis.x
		aim_point += side * 2.2
	elif dist > PURSUIT_RANGE:
		aim_point = PursuitPath.next_corner(global_position, _player_ref.global_position)
	_aim_point = aim_point
	var to_aim: Vector3 = aim_point - global_position
	var forward := -global_transform.basis.z
	var angle := atan2(to_aim.x, to_aim.z) - atan2(forward.x, forward.z)
	angle = wrapf(angle, -PI, PI)
	_steer_input = clampf(angle / MAX_STEER, -1.0, 1.0)

	# Curva cerrada a velocidad alta: levantar el pie antes de girar.
	if dist < 3.0 or (absf(angle) > 0.8 and forward_speed > 10.0):
		_braking = true
		_throttle = 0.0


func _deploy_officers() -> void:
	var officer_scene = load("res://scenes/police/police_officer.tscn")
	for i in 2:
		var officer = officer_scene.instantiate()
		officer.set_player_target(_player_ref)
		get_parent().add_child(officer)
		var offset := global_transform.basis * Vector3(-1.8 + i * 3.6, 0.3, 0.0)
		officer.global_position = global_position + offset
		_officers_deployed += 1


func _drive(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	var brake_force := 0.0

	if _braking and forward_speed > 0.6:
		brake_force = MAX_BRAKE_FORCE
	elif _braking:
		if forward_speed > -REVERSE_SPEED_LIMIT:
			engine_force = REVERSE_FORCE
		else:
			brake_force = PARK_BRAKE
	elif _throttle > 0.0:
		# Jolt empuja +Z con fuerza positiva; se niega para avanzar hacia -Z.
		engine_force = -clampf(MAX_ENGINE_FORCE * ENGINE_FORCE_FACTOR * _throttle,
			0.0, MAX_ENGINE_FORCE)
	elif absf(forward_speed) < 1.0:
		brake_force = PARK_BRAKE

	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right,
			brake_force, BRAKE_FRONT_SHARE)




func _apply_steering(delta: float) -> void:
	var speed := linear_velocity.dot(-global_transform.basis.z)
	var fade := VehicleMotion.steer_fade(speed, STEER_FADE_SPEED, STEER_FADE_MIN)
	_steer = move_toward(_steer, _steer_input * MAX_STEER * fade, STEER_RATE * delta)
	VehicleMotion.apply_ackermann(_front_left, _front_right, _steer, WHEELBASE, TRACK_WIDTH)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


## Entrada programática para el banco de pruebas.
func set_input_override(throttle: float, braking: bool, steer: float) -> void:
	_override = true
	_throttle = clampf(throttle, 0.0, 1.0)
	_braking = braking
	_steer_input = clampf(steer, -1.0, 1.0)


func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if from_player:
		WantedManager.add_crime("police_shot")