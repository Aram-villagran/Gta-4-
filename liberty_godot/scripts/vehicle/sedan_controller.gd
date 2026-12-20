extends VehicleBody3D
## Sedán de 1400 kg con tracción trasera. Puerto de VehicleConfig,
## vehicle_controller.cpp y drivetrain.cpp a un VehicleBody3D de Godot 4:
## misma masa, batalla, vía y geometría de ruedas; dirección Ackermann con
## recorte por velocidad y control de tracción sobre las ruedas traseras.

const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")
const VehicleFX := preload("res://scripts/visual/vehicle_fx.gd")
const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const DriveControls := preload("res://scripts/vehicle/drive_controls.gd")
const VehicleExtras := preload("res://scripts/vehicle/vehicle_extras.gd")
const VehicleRadio := preload("res://scripts/vehicle/vehicle_radio.gd")
const CarHandling := preload("res://scripts/vehicle/car_handling.gd")
const TirePhysics := preload("res://scripts/vehicle/tire_physics.gd")
const SteerAssist := preload("res://scripts/vehicle/steer_assist.gd")
const VehicleMotion := preload("res://scripts/vehicle/vehicle_motion.gd")

@export var wheel_radius := 0.33
@export var wheelbase := 2.60
@export var track_width := 1.55
## Godot reparte engine_force por rueda tractora; el factor ajusta la escala
## respecto a la fuerza física (par de rueda dividido por el radio).
@export var engine_force_factor := 0.65
@export var max_engine_force := 9000.0
@export var max_brake_force := 300.0
const REVERSE_FORCE := 3000.0
const REVERSE_SPEED_LIMIT := 8.0
const PARK_BRAKE := 900.0

const NITRO_FORCE := 5200.0
const NITRO_DRAIN := 0.35
const NITRO_RECHARGE := 0.12

var controlled := false:
	set(value):
		if controlled and not value:  # al bajarse, salir eyectado o explotar, el derrape y la frenada no quedan en bucle
			SfxManager.update_screech(Vector3.ZERO, 0.0)
			SfxManager.update_brake(Vector3.ZERO, 0.0)
		controlled = value
var drivetrain = Drivetrain.new()
var reversing := false

var _steer := 0.0
var _throttle := 0.0
var _braking := false
var _handbrake := false
var _steer_input := 0.0
var _override := false
var _nitro := 1.0
var _nitro_active := false
var _skid_timer := 0.0
var _nitro_flames: GPUParticles3D = null
var _nitro_light: OmniLight3D = null
var _skid_smoke: GPUParticles3D = null
var _extras: Node = null
var _radio: Node = null
var _radio_active := false
var _last_upshifts := 0
var _kick_timer := 0.0
var _tire_physics = TirePhysics.new()
var _assist = SteerAssist.new()
var _wheels: Array = []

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


func _ready() -> void:
	VehicleFX.attach(self)
	_extras = VehicleExtras.attach(self)
	_radio = VehicleRadio.new()
	_radio.name = "VehicleRadio"
	add_child(_radio)
	_build_nitro_effect()
	_skid_smoke = VehicleFX.attach_skid_smoke(self)
	_wheels = [_front_left, _front_right, _rear_left, _rear_right]
	_assist.configure("sedan", true)
	_tire_physics.bind(_front_left, _front_right, _rear_left, _rear_right)


func _physics_process(delta: float) -> void:
	var forward_speed := linear_velocity.dot(-global_transform.basis.z)
	_read_inputs()
	_tire_physics.apply(self, _wheels, delta)
	drivetrain.update(_throttle, forward_speed, delta)
	if controlled and drivetrain.upshifts > _last_upshifts:
		_kick_timer = CarHandling.KICK_TIME
		SfxManager.play_gear_shift(global_position)
	_last_upshifts = drivetrain.upshifts
	if _radio != null and controlled != _radio_active:
		_radio_active = controlled
		_radio.set_driving(controlled)

	if not controlled:
		engine_force = 0.0
		reversing = false
		_nitro_active = false
		_apply_brakes(PARK_BRAKE)
		_tire_physics.handbrake(_rear_left, _rear_right, false, delta)
		_steer = CarHandling.steer(_steer, 0.0, 0.0, delta)
		_assist.reset()
		_apply_ackermann(_steer)
		_update_effects(forward_speed, delta)
		return

	_drive(forward_speed, delta)
	_spin_tires(forward_speed, delta)
	_update_effects(forward_speed, delta)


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
	if GlobalSignals.ui_blocking:
		_throttle = 0.0
		_braking = true
		_handbrake = false
		_steer_input = 0.0
		return
	_throttle = DriveControls.throttle()
	_braking = DriveControls.braking()
	_handbrake = DriveControls.handbrake()
	_steer_input = DriveControls.steer()


## Fija motor y marcha atrás según los pedales y devuelve la fuerza de freno.
func _apply_pedals(forward_speed: float, delta: float) -> float:
	engine_force = 0.0
	reversing = false
	_nitro_active = false
	var brake_force := 0.0

	if _handbrake:
		brake_force = max_brake_force
	## forward_speed = velocidad en dirección -Z (hacia adelante).
	## Positivo = avanza, negativo = retrocede.
	elif _braking and forward_speed > 0.6:
		brake_force = max_brake_force
	elif _braking:
		reversing = forward_speed > -REVERSE_SPEED_LIMIT
		if reversing:
			# Jolt aplica engine_force positivo hacia +Z; la reversa es positiva.
			engine_force = REVERSE_FORCE
		else:
			brake_force = PARK_BRAKE
	elif _throttle > 0.0:
		# Jolt empuja +Z con fuerza positiva: se niega para avanzar hacia -Z.
		engine_force = -_engine_force()
		if Input.is_physical_key_pressed(KEY_SHIFT) and _nitro > 0.0:
			_nitro_active = true
			_nitro = maxf(_nitro - NITRO_DRAIN * delta, 0.0)
			engine_force -= NITRO_FORCE * (0.4 + 0.6 * _nitro)
	elif absf(forward_speed) < 1.0:
		brake_force = PARK_BRAKE
	return brake_force


func _drive(forward_speed: float, delta: float) -> void:
	var brake_force := _apply_pedals(forward_speed, delta)
	_tire_physics.handbrake(_rear_left, _rear_right, _handbrake, delta)
	if _handbrake:
		CarHandling.apply_handbrake(_front_left, _front_right, _rear_left,
			_rear_right, max_brake_force * _assist.drift.rear_brake(_steer_input))
	else:
		_apply_brakes(brake_force, absf(forward_speed) * 3.6, _braking)
	_kick_timer = maxf(_kick_timer - delta, 0.0)
	if _kick_timer > 0.0 and _throttle > 0.0 and engine_force < 0.0:
		engine_force -= CarHandling.KICK_FORCE * (_kick_timer / CarHandling.KICK_TIME)
	_steer = CarHandling.steer(_steer, _assist.shape(self, _steer_input, delta),
		absf(forward_speed) * 3.6, delta)
	# Una llanta reventada tira del volante hacia su lado.
	var bias: float = _extras.steer_bias() if _extras != null else 0.0
	_apply_ackermann(_steer + bias * 0.7 + _assist.counter_angle)


## Reparte el freno por rueda con bias delantero (0,62) como el modelo original.
func _apply_brakes(force: float, kmh: float = 0.0, braking: bool = false) -> void:
	brake = 0.0
	var split: Vector2 = _tire_physics.brakes(kmh, braking, force,
		braking and not _handbrake, get_physics_process_delta_time())
	_front_left.brake = split.x * 0.5
	_front_right.brake = split.x * 0.5
	_rear_left.brake = split.y * 0.5
	_rear_right.brake = split.y * 0.5


func _engine_force() -> float:
	var force: float = drivetrain.wheel_torque / (wheel_radius * 2.0) * engine_force_factor
	return clampf(force, 0.0, max_engine_force)


func _apply_ackermann(angle: float) -> void:
	VehicleMotion.apply_ackermann(_front_left, _front_right, angle, wheelbase, track_width)


func _spin_tires(forward_speed: float, delta: float) -> void:
	var spin := forward_speed / wheel_radius * delta
	for tire in _tires:
		tire.rotate_object_local(Vector3.UP, spin)


## Audio del motor, chirrido, marcas de derrape y flamas azules de nitro.
func _update_effects(forward_speed: float, delta: float) -> void:
	if not _nitro_active:
		_nitro = minf(_nitro + NITRO_RECHARGE * delta, 1.0)
	if _nitro_flames:
		_nitro_flames.emitting = _nitro_active
	if _nitro_light:
		_nitro_light.visible = _nitro_active


	var lateral := linear_velocity.dot(global_transform.basis.x)
	var screech := 0.0
	if absf(forward_speed) > 4.0:
		screech = clampf((absf(lateral) - 2.5) / 6.0, 0.0, 1.0)
	screech = maxf(screech, _tire_physics.screech())
	if _handbrake and absf(forward_speed) > 4.0:
		screech = maxf(screech, 0.55)
	var brake_kmh := absf(forward_speed) * 3.6
	var brake_intensity := 0.0
	if controlled and (_braking or _handbrake) and brake_kmh > 40.0:
		brake_intensity = clampf((brake_kmh - 40.0) / 60.0, 0.15, 1.0)
	if controlled:  # reproductores globales: solo los alimenta el coche que se conduce
		SfxManager.update_screech(global_position, screech)
		SfxManager.update_brake(global_position, brake_intensity)
	if _skid_smoke:
		_skid_smoke.emitting = controlled and screech > 0.25

	if controlled and screech > 0.25:
		_skid_timer -= delta
		if _skid_timer <= 0.0 and not _tire_physics.abs_releasing():
			_skid_timer = 0.05
			ImpactFX.skid_mark(get_tree(), global_position, global_rotation.y)


func _build_nitro_effect() -> void:
	_nitro_flames = GPUParticles3D.new()
	_nitro_flames.name = "NitroFlames"
	_nitro_flames.emitting = false
	_nitro_flames.amount = 24
	_nitro_flames.lifetime = 0.35
	_nitro_flames.local_coords = false
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 0, 1)
	mat.spread = 12.0
	mat.initial_velocity_min = 4.0
	mat.initial_velocity_max = 7.0
	mat.gravity = Vector3(0, 1.5, 0)
	mat.scale_min = 0.25
	mat.scale_max = 0.45
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.72, 1.0, 0.9))
	ramp.set_color(1, Color(0.1, 0.2, 1.0, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	mat.color_ramp = texture
	_nitro_flames.process_material = mat
	ParticleFX.apply(_nitro_flames, 0.28)
	_nitro_flames.position = Vector3(0, 0.1, 2.15)
	add_child(_nitro_flames)

	_nitro_light = OmniLight3D.new()
	_nitro_light.light_color = Color(0.3, 0.55, 1.0)
	_nitro_light.light_energy = 2.5
	_nitro_light.omni_range = 5.0
	_nitro_light.shadow_enabled = false
	_nitro_light.position = Vector3(0, 0.2, 2.4)
	_nitro_light.visible = false
	add_child(_nitro_light)
