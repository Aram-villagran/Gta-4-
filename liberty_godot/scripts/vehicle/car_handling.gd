extends RefCounted
## Dirección sensible a la velocidad, freno de mano trasero y golpe de acople
## del sedán. Vive aparte para que sedan_controller.gd no pase de 300 líneas.

const STEER_SLOW := 0.58
const STEER_MID := 0.42
const STEER_FAST := 0.16
const RATE_SLOW := 4.8
const RATE_FAST := 2.2
const AUTOCENTER := 6.5
## +1.2 m/s² durante 150 ms sobre los 1400 kg del sedán.
const KICK_FORCE := 1680.0
const KICK_TIME := 0.15
const HANDBRAKE_GRIP := 1.05


## Ángulo máximo de dirección interpolado entre 25, 40 y 120 km/h.
static func max_steer(kmh: float) -> float:
	if kmh <= 25.0:
		return STEER_SLOW
	if kmh <= 40.0:
		return lerpf(STEER_SLOW, STEER_MID, (kmh - 25.0) / 15.0)
	if kmh < 120.0:
		return lerpf(STEER_MID, STEER_FAST, (kmh - 40.0) / 80.0)
	return STEER_FAST


## Velocidad del volante: 4.8 rad/s hasta 25 km/h y 2.2 rad/s a 120.
static func steer_rate(kmh: float) -> float:
	if kmh <= 25.0:
		return RATE_SLOW
	if kmh >= 120.0:
		return RATE_FAST
	return lerpf(RATE_SLOW, RATE_FAST, (kmh - 25.0) / 95.0)


## Avanza el volante hacia el objetivo; sin entrada, recentra a 6.5 rad/s.
static func steer(current: float, steer_input: float, kmh: float,
		delta: float) -> float:
	var rate := AUTOCENTER if absf(steer_input) < 0.01 else steer_rate(kmh)
	return move_toward(current, steer_input * max_steer(kmh), rate * delta)


## Freno de mano: solo las ruedas traseras, media fuerza en cada una.
static func apply_handbrake(front_left: VehicleWheel3D,
		front_right: VehicleWheel3D, rear_left: VehicleWheel3D,
		rear_right: VehicleWheel3D, force: float) -> void:
	front_left.brake = 0.0; front_right.brake = 0.0
	rear_left.brake = force * 0.5; rear_right.brake = force * 0.5


## Guarda el agarre trasero al bajar a 1.05 y lo restaura al soltar.
static func handbrake_grip(rear_left: VehicleWheel3D,
		rear_right: VehicleWheel3D, state: Array, active: bool) -> void:
	if active == bool(state[0]):
		return
	state[0] = active
	if active:
		state[1] = rear_left.wheel_friction_slip
		state[2] = rear_right.wheel_friction_slip
		rear_left.wheel_friction_slip = HANDBRAKE_GRIP
		rear_right.wheel_friction_slip = HANDBRAKE_GRIP
	else:
		rear_left.wheel_friction_slip = state[1]
		rear_right.wheel_friction_slip = state[2]
