extends VehicleBody3D
## Vehículo con IA o conducido por el jugador. La clase (sedán, SUV, deportivo,
## camión, grúa) se ajusta por exportadas y la comparten el tráfico y la consola.
## Grupo: "traffic". Lo recicla sim_director.gd al salir del área del jugador.

const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")
const VehicleMotion := preload("res://scripts/vehicle/vehicle_motion.gd")
const VehicleFX := preload("res://scripts/visual/vehicle_fx.gd")
const VehicleExtras := preload("res://scripts/vehicle/vehicle_extras.gd")
const DriveControls := preload("res://scripts/vehicle/drive_controls.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
const Niveles := preload("res://scripts/world/sim_levels.gd")
const SteerAssist := preload("res://scripts/vehicle/steer_assist.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")

@export var wheel_radius := 0.33
@export var wheelbase := 2.60
@export var track_width := 1.55
const MAX_STEER := 0.60
const STEER_RATE := 2.50
const STEER_FADE_SPEED := 55.0
const STEER_FADE_MIN := 0.35
const REVERSE_FORCE := 2000.0
const REVERSE_SPEED_LIMIT := 4.0
const PARK_BRAKE := 800.0
## Freno del jugador por kg, max_brake_force (IA) levanta el eje trasero a alta velocidad.
const PLAYER_BRAKE := 0.16
const PLAYER_HANDBRAKE := 0.11

## Perfil ajustable por escena o por la fábrica de vehículos.
@export var vehicle_class := "sedan"
@export var engine_factor := 0.55
@export var max_engine_force := 7000.0
@export var max_brake_force := 5000.0
@export var brake_front_share := 0.62
@export var ai_target_speed := 14.0

## IA
const SENSOR_RANGE := 18.0
## Hueco que deja el rayo central ante lo que tenga delante (m).
const SENSOR_GAP := 3.0
const PANIC_SPEED_MULT := 2.2
const PANIC_DURATION := 8.0

var controlled := false
## ¿Lo ve la cámara? Lo escribe sim_director.gd a 20 Hz.
var watched := true
var drivetrain = Drivetrain.new()
var reversing := false

var _steer := 0.0
var _throttle := 0.0
var _braking := false
var _handbrake := false
var _steer_input := 0.0

var route = LaneRoute.new()
var _state := "drive"  # drive, panic, reverse_maneuver
var _state_timer := 0.0
var _target_waypoint: Vector3 = Vector3.ZERO
## Salida del cruce que viene si toca girar, o INF (intermitentes).
var _next_waypoint := Vector3.INF
## Punto del carril al que apunta el volante.
var _aim := Vector3.INF
var _panic_timer := 0.0
var _player_reference = null
var _extras: Node = null
var _assist = SteerAssist.new()

@onready var _front_left: VehicleWheel3D = $WheelFrontLeft
@onready var _front_right: VehicleWheel3D = $WheelFrontRight
@onready var _rear_left: VehicleWheel3D = $WheelRearLeft
@onready var _rear_right: VehicleWheel3D = $WheelRearRight
@onready var _sensor_center: RayCast3D = $SensorCenter
@onready var _sensor_left: RayCast3D = $SensorLeft
@onready var _sensor_right: RayCast3D = $SensorRight
@onready var _tires: Array[MeshInstance3D] = [$WheelFrontLeft/Tire, $WheelFrontRight/Tire, $WheelRearLeft/Tire, $WheelRearRight/Tire]

func _ready() -> void:
	_sensor_center.target_position = Vector3(0.0, 0.0, -SENSOR_RANGE)
	_sensor_left.target_position = Vector3(-1.2, 0.0, -SENSOR_RANGE * 0.7)
	_sensor_right.target_position = Vector3(1.2, 0.0, -SENSOR_RANGE * 0.7)
	_sensor_center.enabled = true
	_sensor_left.enabled = false
	_sensor_right.enabled = false
	add_to_group("traffic")
	add_to_group("vehicles")
	GlobalSignals.shots_fired.connect(_on_shots_fired)
	VehicleFX.attach(self)
	_assist.configure(vehicle_class)
	_extras = VehicleExtras.attach(self)

func _physics_process(delta: float) -> void:
	var forward_speed := PhysicsBubble.speed_of(self)
	if controlled:
		_drive_player(forward_speed, delta)
		VehicleMotion.spin_tires(_tires, forward_speed, wheel_radius, delta)
		return
	if not is_instance_valid(_player_reference):
		_player_reference = get_tree().get_first_node_in_group("player")
		if _player_reference == null:
			return
	if has_meta(&"parked") and VehicleAccess.parked(self, _player_reference, Niveles.RADIO[1]): return  # robado y aparcado
	# A la vista avanza en cada tick, fuera de cuadro los tres juntos en el suyo.
	var travel := 0.0
	if PhysicsBubble.is_body_frozen(self):
		var every: int = Niveles.TICKS[1]
		if (Engine.get_physics_frames() + get_instance_id()) % every != 0:
			if watched: global_position -= global_transform.basis.z * forward_speed * delta
			return
		if watched: travel = delta
		delta *= every
	drivetrain.update(_throttle, forward_speed, delta)
	_follow_route(forward_speed, delta)
	var kin: bool = PhysicsBubble.tick(self, delta, travel)
	if _sensor_center.enabled == kin: _sensor_center.enabled = not kin
	if kin: return
	_update_state(delta)
	_execute_state(forward_speed, delta)
	_apply_steering(delta)
	VehicleMotion.spin_tires(_tires, forward_speed, wheel_radius, delta)

## Carril, curvas, semáforos y coche de delante salen de la ruta. Una velocidad
## objetivo a cero antes de engancharse deja el coche quieto (vehicle_cli.gd).
func _follow_route(speed: float, delta: float) -> void:
	if not route.ready():
		if ai_target_speed <= 0.0: return
		route.setup(2.0 * wheelbase, hash(name))
		route.attach(global_position, -global_transform.basis.z)
	route.step(global_position, speed, delta)
	ai_target_speed = route.limit
	_aim = route.aim
	_target_waypoint = route.to_point()
	_next_waypoint = route.after_point() if route.turning() else Vector3.INF

## Anillo visual: sin cuerpo ni script propio, el director lo pasea por su carril.
func far_step(delta: float) -> void:
	var speed := move_toward(linear_velocity.length(), route.limit, PhysicsBubble.KIN_ACCEL * delta)
	route.step(global_position, speed, delta)
	ai_target_speed = route.limit
	linear_velocity = route.heading * speed

func far_glide(delta: float) -> void:
	var speed := linear_velocity.length()
	var spot: Vector3 = route.glide(global_position, speed * delta)
	global_transform = Transform3D(Basis.looking_at(route.heading), spot)
	linear_velocity = route.heading * speed

func _drive_player(forward_speed: float, delta: float) -> void:
	var throttle := DriveControls.throttle()
	_handbrake = DriveControls.handbrake()
	var braking := DriveControls.braking()
	drivetrain.update(throttle, forward_speed, delta)
	_braking = braking
	engine_force = 0.0
	reversing = false
	var brake_force := 0.0

	if _handbrake:
		brake_force = mass * PLAYER_HANDBRAKE * _assist.drift.rear_brake(DriveControls.steer())
	elif braking and forward_speed > 0.6:
		brake_force = mass * PLAYER_BRAKE
	elif braking:
		reversing = true
		if forward_speed > -REVERSE_SPEED_LIMIT:
			engine_force = REVERSE_FORCE
		else:
			brake_force = PARK_BRAKE
	elif throttle > 0.0:
		engine_force = -VehicleMotion.engine_force(drivetrain, wheel_radius,
			engine_factor, max_engine_force)
	elif absf(forward_speed) < 1.0:
		brake_force = PARK_BRAKE

	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right, brake_force, 0.0 if _handbrake else brake_front_share)
	var bias: float = _extras.steer_bias() if _extras != null else 0.0
	var fade := VehicleMotion.steer_fade(forward_speed, STEER_FADE_SPEED, STEER_FADE_MIN)
	_steer = move_toward(_steer, _assist.shape(self, DriveControls.steer(), delta) * MAX_STEER * fade + bias * 0.25, STEER_RATE * delta)
	VehicleMotion.apply_ackermann(_front_left, _front_right, _steer + bias + _assist.counter_angle, wheelbase, track_width)

func _update_state(delta: float) -> void:
	_state_timer += delta
	if _panic_timer > 0.0:
		_panic_timer -= delta
		if _state != "panic":
			_state = "panic"
			_state_timer = 0.0
	elif _state == "panic":
		_state = "drive"
		_state_timer = 0.0
		route.attach(global_position, -global_transform.basis.z)
	var center_hit := _sensor_center.is_colliding()
	if center_hit:
		var collider = _sensor_center.get_collider()
		if collider and (collider.is_in_group("player") or collider.is_in_group("pedestrians")
				or collider.is_in_group("vehicles")):
			var room: float = global_position.distance_to(_sensor_center.get_collision_point()) \
				- route.half_length - SENSOR_GAP
			ai_target_speed = minf(ai_target_speed, sqrt(2.0 * LaneRoute.BRAKE * maxf(room, 0.0)))
	_braking = _state == "drive" and ai_target_speed < linear_velocity.length() - 1.0

func _execute_state(forward_speed: float, delta: float) -> void:
	match _state:
		"drive":
			_drive_normal(forward_speed, delta)
		"panic":
			_drive_panic(forward_speed, delta)
		"reverse_maneuver":
			_reverse_maneuver(forward_speed, delta)

func _drive_normal(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	reversing = false
	var brake_force := 0.0
	var speed_error := ai_target_speed - forward_speed
	_throttle = clampf(speed_error * 0.08, 0.0, 1.0) if ai_target_speed > 0.2 else 0.0
	if _throttle > 0.0:
		# Jolt empuja +Z con fuerza positiva, se niega para avanzar hacia -Z.
		engine_force = -VehicleMotion.engine_force(drivetrain, wheel_radius, engine_factor, max_engine_force)
	elif speed_error < -0.5:
		brake_force = clampf(-speed_error * 0.03 * mass, PARK_BRAKE * 0.1, max_brake_force)
	elif absf(forward_speed) < 1.0:
		brake_force = PARK_BRAKE
	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right, brake_force, brake_front_share)
	_steer_toward_waypoint()

func _drive_panic(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	reversing = false
	var panic_speed: float = route.cruise * PANIC_SPEED_MULT
	var speed_error := panic_speed - forward_speed
	_throttle = clampf(speed_error * 0.12, 0.7, 1.0)
	engine_force = -VehicleMotion.engine_force(drivetrain, wheel_radius,
		engine_factor, max_engine_force)
	var jitter := sin(_state_timer * 15.0) * 0.4
	_steer_input = clampf(_steer_input + jitter * delta * 3.0, -1.0, 1.0)
	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right, 0.0, brake_front_share)

func _reverse_maneuver(_forward_speed: float, _delta: float) -> void:
	reversing = true
	engine_force = REVERSE_FORCE
	if _state_timer > 2.0:
		_state = "drive"
		_state_timer = 0.0

func _steer_toward_waypoint() -> void:
	if _aim == Vector3.INF: return
	var to_target := (_aim - global_position).normalized()
	var forward := -global_transform.basis.z
	var angle := atan2(to_target.x, to_target.z) - atan2(forward.x, forward.z)
	angle = wrapf(angle, -PI, PI)
	_steer_input = clampf(angle / MAX_STEER, -1.0, 1.0)

func _apply_steering(delta: float) -> void:
	var speed := linear_velocity.dot(-global_transform.basis.z)
	var fade := VehicleMotion.steer_fade(speed, STEER_FADE_SPEED, STEER_FADE_MIN)
	var bias: float = _extras.steer_bias() if _extras != null else 0.0
	_steer = move_toward(_steer, _steer_input * MAX_STEER * fade, STEER_RATE * delta)
	VehicleMotion.apply_ackermann(_front_left, _front_right, _steer + bias, wheelbase, track_width)

func trigger_panic() -> void:
	_panic_timer = PANIC_DURATION

func _on_shots_fired(shot_position: Vector3, _weapon_type: int) -> void:
	if global_position.distance_to(shot_position) < 40.0:
		trigger_panic()

func speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	# El daño real lo gestiona VehicleHealth, aquí solo reacciona al pánico.
	trigger_panic()
