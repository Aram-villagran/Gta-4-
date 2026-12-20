extends RefCounted
## Deriva con freno de mano por clase. Perfil corto: ángulo contenido y preciso.
## Perfil largo, «el tacón»: más ángulo y conserva la inercia. La guiñada
## persigue el ángulo objetivo mientras se mantienen freno de mano y giro, y
## se amortigua al soltar. Convención: volante, guiñada y deriva positivos = izquierda.

## Clases de perfil largo; las demás usan el corto. El sedán propio lo pide aparte.
const LONG_CLASSES := ["sports", "aston_gt", "super_exotic"]
const SHORT_SLIP := 0.60
const SHORT_YAW := 0.38
const SHORT_RECOVERY := 3.0
const LONG_SLIP := 0.80
const LONG_YAW := 0.52
const LONG_RECOVERY := 2.0
## Freno trasero que queda girando a tope en el perfil largo.
const LONG_REAR_BRAKE := 0.85
## Guiñada extra (rad/s) por cada radián que falta para el ángulo objetivo.
const SLIP_GAIN := 6.0
const YAW_MAX := 1.0
const YAW_RATE := 12.0
## Tope sin giro o con S: cae a YAW_SLIDE cuando la deriva llega a SLIP_FULL.
const YAW_SLIDE := 0.15
const SLIP_SOFT := 0.15
const SLIP_FULL := 0.50
const STEER_MIN := 0.1
## Por debajo de estas velocidades (m/s) no se fuerza la guiñada.
const SPEED_MIN := 3.0
const SPEED_FULL := 8.0
const RECOVERY_TIME := 1.0

var _slip := SHORT_SLIP
var _yaw := SHORT_YAW
var _recovery := SHORT_RECOVERY
var _rear_brake := 1.0
var _limit_braking := false
var _recovery_left := 0.0


## Elige el perfil una sola vez; el tick físico solo lee números.
func configure(vehicle_class: String, own_sedan: bool) -> void:
	var long := own_sedan or vehicle_class in LONG_CLASSES
	_slip = LONG_SLIP if long else SHORT_SLIP
	_yaw = LONG_YAW if long else SHORT_YAW
	_recovery = LONG_RECOVERY if long else SHORT_RECOVERY
	_rear_brake = LONG_REAR_BRAKE if long else 1.0
	_limit_braking = own_sedan


## Fracción del freno de mano trasero según el giro.
func rear_brake(steer_input: float) -> float:
	return lerpf(1.0, _rear_brake, absf(steer_input))


## Corrige la guiñada del tick según freno de mano, recuperación o frenada.
func apply(body: RigidBody3D, steer_input: float, slip: float, yaw_rate: float,
		handbrake: bool, braking: bool, delta: float) -> void:
	var target := yaw_rate
	if handbrake:
		_recovery_left = RECOVERY_TIME
		if absf(steer_input) > STEER_MIN and steer_input * slip > -SLIP_SOFT:
			target = _drift_yaw(steer_input, slip)
		else:
			target = _capped_yaw(slip, yaw_rate)
	elif _recovery_left > 0.0:
		_recovery_left -= delta
		if absf(slip) > SLIP_SOFT:
			target = -slip * _recovery
	elif _limit_braking and braking and absf(slip) > SLIP_SOFT:
		target = _capped_yaw(slip, yaw_rate)
	if target == yaw_rate:
		return
	var speed := smoothstep(SPEED_MIN, SPEED_FULL, body.linear_velocity.length())
	body.angular_velocity += body.global_transform.basis.y * (target - yaw_rate) \
		* (1.0 - exp(-YAW_RATE * delta)) * speed


## Guiñada que lleva la deriva al objetivo, nunca bajo el piso hasta alcanzarlo. Ya
## asentada baja a lo que gira la trayectoria: sostener el piso acabaría en trompo.
func _drift_yaw(steer_input: float, slip: float) -> float:
	return clampf(steer_input * _yaw + (steer_input * _slip - slip) * SLIP_GAIN,
		-YAW_MAX, YAW_MAX)


## Enderezar (guiñada contraria a la deriva) conserva el tope alto para que el
## contravolante siga mandando.
func _capped_yaw(slip: float, yaw_rate: float) -> float:
	var limit := YAW_MAX
	if yaw_rate * slip > 0.0:
		limit = lerpf(YAW_MAX, YAW_SLIDE, smoothstep(SLIP_SOFT, SLIP_FULL, absf(slip)))
	return clampf(yaw_rate, -limit, limit)


func reset() -> void:
	_recovery_left = 0.0
