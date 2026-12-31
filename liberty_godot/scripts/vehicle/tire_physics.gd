extends RefCounted
## Física de neumáticos por rueda: curva de agarre con pérdida progresiva,
## barra estabilizadora activa, ABS pulsante y freno de mano trasero.
## No altera el agarre en recta: solo actúa cuando hay deslizamiento lateral,
## balanceo o frenada a fondo, así que la calibración base del sedán se
## conserva.

const GRIP_PEAK_FRONT := 1.95
const GRIP_PEAK_REAR := 1.85
## Fracción de agarre que queda derrapando a tope.
const GRIP_LOSS_FACTOR := 0.675
const SLIP_START := 1.8
const SLIP_FULL := 6.5
const SURFACE_DRY := 1.0
const SURFACE_SIDEWALK := 0.82
const SURFACE_RAIN := 0.75
const ANTI_ROLL_FRONT := 2400.0
const ANTI_ROLL_REAR := 2100.0
const ANTI_ROLL_DAMPING := 0.18
const BRAKE_FRONT_SHARE := 0.64
const ABS_SPEED_KMH := 55.0
const ABS_BRAKE := 0.85
const ABS_HZ := 18.0
const ABS_DUTY := 0.84
const ABS_RELEASE := 0.25
## Presión extra del ABS: Jolt a 60 ticks y 2 pasos frena menos por encima de 55 km/h.
## Con 1.5 el 100-0 vuelve a la distancia de la base (33.4 m) sin tocar nada más.
const ABS_BOOST := 1.5
const HANDBRAKE_GRIP := 1.02
const HANDBRAKE_TIME := 0.08

var _grip: Dictionary = {}
var _curved: Dictionary = {}
var _handbrake_t := 0.0
## Agarre trasero previo al freno de mano, por rueda, mientras dura la rampa.
var _handbrake_base: Dictionary = {}
var _abs_t := 0.0
var _screech := 0.0
## Chasis que aporta «el tacón» (multiplicador de agarre trasero acotado).
var _chassis: Node = null
var _chassis_body: Node = null


## Guarda el agarre de fábrica de cada rueda y prepara el estado.
func bind(front_left: VehicleWheel3D, front_right: VehicleWheel3D,
		rear_left: VehicleWheel3D, rear_right: VehicleWheel3D) -> void:
	_grip = {}
	for wheel in [front_left, front_right, rear_left, rear_right]:
		_grip[wheel] = wheel.wheel_friction_slip


## Multiplicador de superficie: asfalto seco, acera/tierra o lluvia.
static func surface_multiplier(on_sidewalk: bool, raining: bool) -> float:
	var value := SURFACE_SIDEWALK if on_sidewalk else SURFACE_DRY
	if raining:
		value *= SURFACE_RAIN
	return value


## Aplica la curva de agarre y la barra estabilizadora; devuelve el chirrido
## normalizado (0-1) que alimenta el audio de derrape. Solo reescribe el
## agarre cuando hay deslizamiento y lo devuelve al salir, así convive con el
## multiplicador de lluvia que ya aplica WeatherSystem sobre las ruedas.
func apply(body: VehicleBody3D, wheels: Array, delta: float,
		surface: float = SURFACE_DRY) -> float:
	if _grip.is_empty():
		return 0.0
	if _chassis_body != body:
		_chassis_body = body
		_chassis = body.get_node_or_null("ChassisDynamics")
	var rear_mult := 1.0
	if _chassis != null:
		rear_mult = clampf(float(_chassis.get("rear_lat_grip_mult")), 0.7, 1.0)
	var worst := 0.0
	for i in wheels.size():
		var wheel: VehicleWheel3D = wheels[i]
		var slip := lateral_slip(body, wheel)
		worst = maxf(worst, slip)
		var t := clampf((slip - SLIP_START) / (SLIP_FULL - SLIP_START), 0.0, 1.0)
		var factor := lerpf(1.0, GRIP_LOSS_FACTOR, t) * surface
		if i >= 2:
			factor *= rear_mult
		if factor < 0.999:
			if not _curved.has(wheel):
				_curved[wheel] = float(_handbrake_base.get(wheel, wheel.wheel_friction_slip))
			wheel.wheel_friction_slip = float(_curved[wheel]) * factor
		elif _curved.has(wheel):
			wheel.wheel_friction_slip = float(_curved[wheel])
			_curved.erase(wheel)
	_screech = clampf((worst - SLIP_START) / (SLIP_FULL - SLIP_START), 0.0, 1.0)
	_anti_roll(body, wheels[0], wheels[1], ANTI_ROLL_FRONT)
	_anti_roll(body, wheels[2], wheels[3], ANTI_ROLL_REAR)
	return _screech


## Velocidad lateral del punto de contacto de la rueda, en m/s.
static func lateral_slip(body: VehicleBody3D, wheel: VehicleWheel3D) -> float:
	var point := wheel.global_position - body.global_position
	var velocity := body.linear_velocity + body.angular_velocity.cross(point)
	return absf(velocity.dot(wheel.global_transform.basis.x))


## Barra estabilizadora: par correctivo desde el hundimiento diferencial de
## las dos ruedas del eje, más un amortiguamiento del balanceo.
func _anti_roll(body: VehicleBody3D, left: VehicleWheel3D,
		right: VehicleWheel3D, stiffness: float) -> void:
	var inverse := body.global_transform.affine_inverse()
	var left_y: float = (inverse * left.global_position).y
	var right_y: float = (inverse * right.global_position).y
	var travel := left_y - right_y
	var track := left.position.distance_to(right.position)
	if track < 0.01:
		return
	var roll_rate := body.angular_velocity.dot(body.global_transform.basis.z)
	var force := stiffness * travel + ANTI_ROLL_DAMPING * roll_rate * track
	var torque := -force * track * 0.5
	body.apply_torque(body.global_transform.basis.z * clampf(torque, -6000.0, 6000.0))


## Reparto de frenada 64/36 con ABS pulsante por encima de 55 km/h.
func brakes(kmh: float, braking: bool, force: float, abs_enabled: bool,
		delta: float) -> Vector2:
	if not braking or force <= 0.0:
		_abs_t = 0.0
		return Vector2(force * BRAKE_FRONT_SHARE, force * (1.0 - BRAKE_FRONT_SHARE))
	if abs_enabled and kmh > ABS_SPEED_KMH and force > 300.0 * ABS_BRAKE:
		force *= ABS_BOOST
		_abs_t = fmod(_abs_t + delta * ABS_HZ, 1.0)
		if _abs_t > ABS_DUTY:
			force *= ABS_RELEASE
	else:
		_abs_t = 0.0
	return Vector2(force * BRAKE_FRONT_SHARE, force * (1.0 - BRAKE_FRONT_SHARE))


## Freno de mano: baja el agarre trasero a 1.02 en 0.08 s desde el agarre que
## tenía la rueda al tirar de él, y lo devuelve exacto al terminar la rampa.
func handbrake(rear_left: VehicleWheel3D, rear_right: VehicleWheel3D,
		active: bool, delta: float) -> void:
	_handbrake_t = move_toward(_handbrake_t, 1.0 if active else 0.0,
		delta / HANDBRAKE_TIME)
	_handbrake_wheel(rear_left)
	_handbrake_wheel(rear_right)


## Base = agarre sin la curva de deslizamiento (la de _curved si está activa),
## así lluvia y garaje, que escriben sobre ella, se conservan al soltar.
func _handbrake_wheel(wheel: VehicleWheel3D) -> void:
	if _handbrake_t <= 0.0:
		if _handbrake_base.has(wheel):
			wheel.wheel_friction_slip = float(_handbrake_base[wheel])
			_handbrake_base.erase(wheel)
		return
	if not _handbrake_base.has(wheel):
		_handbrake_base[wheel] = float(_curved.get(wheel, wheel.wheel_friction_slip))
	wheel.wheel_friction_slip = lerpf(float(_handbrake_base[wheel]), HANDBRAKE_GRIP,
		_handbrake_t)


func screech() -> float:
	return _screech


func is_handbraking() -> bool:
	return _handbrake_t > 0.0


## ABS en fase de liberación: útil para las marcas intermitentes de frenada.
func abs_releasing() -> bool:
	return _abs_t > ABS_DUTY
