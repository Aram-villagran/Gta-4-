extends RefCounted
## Lectura de mandos compartida por todos los vehículos: teclado y gamepad.
## Los gatillos RT/LT son analógicos; el stick izquierdo sustituye a A/D.

const TRIGGER_DEADZONE := 0.12
const STICK_DEADZONE := 0.18


static func throttle() -> float:
	var value := 1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0
	var trigger := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	if trigger > TRIGGER_DEADZONE:
		value = maxf(value, trigger)
	return clampf(value, 0.0, 1.0)


static func braking() -> bool:
	if Input.is_physical_key_pressed(KEY_S):
		return true
	return Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_DEADZONE


static func handbrake() -> bool:
	return Input.is_physical_key_pressed(KEY_SPACE) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_B)


## +1 gira a la izquierda, -1 a la derecha (igual que A/D).
static func steer() -> float:
	var value := 0.0
	if Input.is_physical_key_pressed(KEY_A):
		value += 1.0
	if Input.is_physical_key_pressed(KEY_D):
		value -= 1.0
	var axis := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(axis) > STICK_DEADZONE:
		value = -axis
	return clampf(value, -1.0, 1.0)
