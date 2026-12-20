extends RefCounted
## Asistencia de dirección del coche que conduce el jugador:
##  - Sensibilidad dependiente de la velocidad: curva expo que, a más
##    velocidad, suaviza el centro del recorrido (mando analógico) y filtra
##    la entrada digital con una constante de tiempo más lenta, sin quitar
##    el giro máximo que ya limita CarHandling.
##  - Contravolante progresivo: cuando el ángulo de deriva (beta) supera una
##    zona muerta, añade un ángulo que apunta las ruedas hacia la trayectoria
##    real y amortigua el yaw; entra con smoothstep, cede si el jugador ya
##    contravolantea y casi desaparece con el freno de mano (derrape
##    intencionado) para volver al soltarlo.
## Convención: volante positivo = izquierda; el contravolante es -beta.

const VehicleProfiles := preload("res://scripts/vehicle/vehicle_profiles.gd")

## Velocidad (km/h) a la que la asistencia empieza y llega a pleno efecto.
const ASSIST_MIN_KMH := 15.0
const ASSIST_FULL_KMH := 32.0
## Rango de velocidad (km/h) sobre el que crece la expo de la dirección.
const EXPO_LOW_KMH := 20.0
const EXPO_HIGH_KMH := 140.0
## «El tacón»: con volante por encima de 0.28 la zaga rota más; por debajo no
## se toca nada (0-100 y frenada en recta quedan idénticas).
const TACON_STEER := 0.28
const TACON_BLEND := 0.22
const TACON_DEADZONE := 0.14
const TACON_COUNTER_MAX := 0.56
const TACON_YAW_GAIN := 0.05
const TACON_YAW_CLAMP := 0.10
const TACON_RATE := 9.0
## Freno de mano: guiñada máxima (rad/s) sin deriva. Cae a HANDBRAKE_YAW_SLIDE
## cuando la deriva llega a HANDBRAKE_SLIP_FULL: desliza, pero no trompea.
const HANDBRAKE_YAW_MAX := 1.0
const HANDBRAKE_YAW_SLIDE := 0.15
const HANDBRAKE_SLIP_SOFT := 0.15
const HANDBRAKE_SLIP_FULL := 0.50
const HANDBRAKE_YAW_RATE := 12.0

## Ángulo de contravolante aplicado (rad), además del volante del jugador.
var counter_angle := 0.0
## Deriva medida en el último tick (rad), para pruebas y depuración.
var slip_angle := 0.0
var _params: Dictionary = {}
var _class := ""
var _smoothed := 0.0
var _tacon := 0.0


## Parámetros de la clase; se recalculan si el coche cambia de clase.
func params_for(body: Node) -> Dictionary:
	var key := str(body.get("vehicle_class")) if body.get("vehicle_class") != null else "sedan"
	if key != _class or _params.is_empty():
		_class = key
		_params = VehicleProfiles.handling(key)
	return _params


## Curva expo: lineal con expo 0, cúbica con expo 1. Mantiene el extremo.
static func expo_curve(value: float, expo: float) -> float:
	var x := clampf(value, -1.0, 1.0)
	var e := clampf(expo, 0.0, 1.0)
	return x * (1.0 - e) + x * x * x * e


## Expo en función de la velocidad (km/h) y de la clase.
static func expo_for(kmh: float, p: Dictionary) -> float:
	var t := smoothstep(EXPO_LOW_KMH, EXPO_HIGH_KMH, kmh)
	return lerpf(float(p["expo_low"]), float(p["expo_high"]), t)


## Ángulo de contravolante objetivo para una deriva beta (rad), un yaw
## (rad/s), la velocidad (km/h) y la entrada del jugador.
static func counter_target(beta: float, yaw_rate: float, kmh: float,
		steer_input: float, handbrake: bool, p: Dictionary,
		pulse: float = 0.0) -> float:
	var gate := smoothstep(ASSIST_MIN_KMH, ASSIST_FULL_KMH, kmh)
	if gate <= 0.0:
		return 0.0
	# Zona muerta de «el tacón»: por debajo de 0.14 rad no corrige.
	var dead := maxf(float(p["slip_deadzone"]), TACON_DEADZONE)
	var excess := signf(beta) * maxf(absf(beta) - dead, 0.0)
	# Entrada progresiva: el ángulo crece suave a partir de la zona muerta.
	var ramp := smoothstep(0.0, float(p["slip_ramp"]), absf(excess))
	var target := -excess * float(p["counter_gain"]) * ramp
	# Amortiguación del yaw solo mientras desliza.
	target -= yaw_rate * float(p["yaw_damping"]) * ramp
	# Si el jugador ya gira hacia la deriva, la ayuda cede.
	if steer_input * -beta > 0.0:
		target *= 1.0 - clampf(absf(steer_input), 0.0, 1.0) * float(p["yield_to_driver"])
	if handbrake:
		target *= 0.25
	var limit := lerpf(float(p["counter_max"]), TACON_COUNTER_MAX,
		clampf(pulse, 0.0, 1.0))
	return clampf(target * gate, -limit, limit)


## Devuelve la entrada de dirección ya moldeada por la velocidad y actualiza
## counter_angle. Llamar una vez por tick físico del coche conducido.
func shape(body: Node3D, steer_input: float, delta: float) -> float:
	if delta <= 0.0 or body == null:
		return steer_input
	params_for(body)
	var basis := body.global_transform.basis
	var vel: Vector3 = body.get("linear_velocity") if body.get("linear_velocity") != null else Vector3.ZERO
	var ang: Vector3 = body.get("angular_velocity") if body.get("angular_velocity") != null else Vector3.ZERO
	var v_fwd := vel.dot(-basis.z)
	var v_lat := vel.dot(basis.x)
	var kmh := absf(v_fwd) * 3.6
	# Marcha atrás o casi parado: sin deriva significativa que corregir.
	slip_angle = atan2(v_lat, maxf(absf(v_fwd), 1.0)) if v_fwd > 0.5 else 0.0
	var yaw_rate := ang.dot(basis.y)
	var handbrake: bool = body.get("_handbrake") == true
	if handbrake and body is RigidBody3D:
		limit_handbrake_yaw(body, yaw_rate, delta)
	_update_counter(steer_input, v_fwd, yaw_rate, handbrake, delta)
	return _filter_input(steer_input, kmh, delta)


## Acota la guiñada del freno de mano. Enderezar (guiñada contraria a la
## deriva) conserva el tope alto para que el contravolante siga mandando.
func limit_handbrake_yaw(body: RigidBody3D, yaw_rate: float, delta: float) -> void:
	var limit := HANDBRAKE_YAW_MAX
	if yaw_rate * slip_angle > 0.0:
		limit = lerpf(HANDBRAKE_YAW_MAX, HANDBRAKE_YAW_SLIDE,
			smoothstep(HANDBRAKE_SLIP_SOFT, HANDBRAKE_SLIP_FULL, absf(slip_angle)))
	var excess := yaw_rate - clampf(yaw_rate, -limit, limit)
	if excess != 0.0:
		body.angular_velocity -= body.global_transform.basis.y * excess \
			* (1.0 - exp(-HANDBRAKE_YAW_RATE * delta))


## Actualiza counter_angle con la deriva medida y el pulso de «el tacón».
func _update_counter(steer_input: float, v_fwd: float, yaw_rate: float,
		handbrake: bool, delta: float) -> void:
	var p := _params
	var turn := smoothstep(TACON_STEER, TACON_STEER + 0.18, absf(steer_input))
	_tacon = lerpf(_tacon, turn if v_fwd > 1.0 else 0.0,
		1.0 - exp(-TACON_RATE * delta))
	if _tacon < 0.001:
		_tacon = 0.0
	var target := counter_target(slip_angle, yaw_rate, absf(v_fwd) * 3.6, steer_input,
		handbrake, p, _tacon)
	if _tacon > 0.0:
		# +22 % de tasa de guiñada solo sin deriva: en cuanto aparece beta manda
		# el estabilizador progresivo y el pulso se apaga para no trompear.
		var stability := 1.0 - smoothstep(TACON_DEADZONE,
			TACON_DEADZONE + 0.06, absf(slip_angle))
		var yaw_target := steer_input * maxf(v_fwd, 0.0) / 2.6 * (1.0 + TACON_BLEND)
		target += clampf((yaw_target - yaw_rate) * TACON_YAW_GAIN,
			-TACON_YAW_CLAMP, TACON_YAW_CLAMP) * _tacon * stability
	var k := 1.0 - exp(-float(p["counter_rate"]) * delta)
	counter_angle = lerpf(counter_angle, target, k)
	if not is_finite(counter_angle):
		counter_angle = 0.0


## Sensibilidad: expo para mando y filtro más lento a alta velocidad.
func _filter_input(steer_input: float, kmh: float, delta: float) -> float:
	var p := _params
	var curved := expo_curve(steer_input, expo_for(kmh, p))
	var t := smoothstep(EXPO_LOW_KMH, EXPO_HIGH_KMH, kmh)
	var tau_rate := lerpf(float(p["input_rate_low"]), float(p["input_rate_high"]), t)
	# Soltar o invertir el volante responde siempre rápido.
	if absf(curved) < absf(_smoothed) or curved * _smoothed < 0.0:
		tau_rate = float(p["input_rate_low"])
	_smoothed = lerpf(_smoothed, curved, 1.0 - exp(-tau_rate * delta))
	if absf(_smoothed - curved) < 0.001:
		_smoothed = curved
	return _smoothed


## Pone a cero el estado (al bajarse o al teletransportar el coche).
func reset() -> void:
	counter_angle = 0.0
	slip_angle = 0.0
	_smoothed = 0.0
	_tacon = 0.0
