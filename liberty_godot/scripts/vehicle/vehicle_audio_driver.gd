extends Node3D
## Audio del vehículo: monta el sintetizador multicapa del motor y le pasa las
## lecturas físicas del VehicleBody3D padre (vueltas, gas, velocidad y
## deslizamiento lateral de las ruedas traseras). Se añade como hijo:
## `VehicleAudioDriver.attach(vehículo)`. Tolera que falten drivetrain y ruedas.

const EngineSynth := preload("res://scripts/audio/engine_synth.gd")

## Velocidad de suavizado (1/s) de cada lectura, para no escalonar el audio
## entre fotogramas de física.
const RPM_SMOOTH := 10.0
const THROTTLE_SMOOTH := 7.0
const SPEED_SMOOTH := 8.0
const SLIP_SMOOTH := 14.0
## Sin drivetrain las vueltas se estiman desde la velocidad: 45 RPM por km/h
## sobre un ralentí fijo.
const FALLBACK_RPM_PER_KMH := 45.0
const FALLBACK_IDLE_RPM := 850.0
const FALLBACK_MAX_RPM := 6500.0
## Fuerza de motor que equivale a fondo, para el gas estimado.
const ENGINE_FORCE_FULL := 2600.0
## Deslizamiento equivalente (m/s) que aporta el agarre perdido de la rueda.
const GRIP_SLIP_SCALE := 6.0
## Freno trasero por encima de este valor con el delantero a cero es el de mano.
const HANDBRAKE_BRAKE := 40.0
const HANDBRAKE_MIN_SPEED := 1.0
## Ticks entre lecturas de un coche que no lleva el jugador.
const AI_EVERY := 3

var _parent: VehicleBody3D = null
var _synth = null
var _rear: Array[VehicleWheel3D] = []
var _front: Array[VehicleWheel3D] = []
var _grip_base: Array[float] = []
var _rpm := 0.0
var _throttle := 0.0
var _speed := 0.0
var _slip := 0.0
var _last_gear := 0
var _has_gear := false


## Monta el nodo en el vehículo sin duplicarlo si ya estaba.
static func attach(vehicle: VehicleBody3D) -> Node3D:
	var existing := vehicle.get_node_or_null("VehicleAudio")
	if existing != null:
		return existing
	var node := Node3D.new()
	node.name = "VehicleAudio"
	node.set_script(load("res://scripts/vehicle/vehicle_audio_driver.gd"))
	vehicle.add_child(node)
	return node


func _ready() -> void:
	_parent = get_parent() as VehicleBody3D
	_rear = [_wheel("WheelRearLeft"), _wheel("WheelRearRight")]
	_front = [_wheel("WheelFrontLeft"), _wheel("WheelFrontRight")]
	for wheel in _rear:
		_grip_base.append(wheel.wheel_friction_slip if wheel != null else 0.0)
	_last_gear = _gear()
	_has_gear = _last_gear > 0
	_synth = EngineSynth.create(self)
	if _synth == null:
		# Sin audio disponible el nodo sigue existiendo, pero no hace nada.
		set_physics_process(false)
		return
	_synth.set_active(true)


func _physics_process(delta: float) -> void:
	if _synth == null or _parent == null:
		return
	# El tráfico se oye igual con el motor calculado a 20 Hz, el del jugador va a 60.
	_synth.every = 1 if _parent.get(&"controlled") == true else AI_EVERY
	if (Engine.get_physics_frames() + get_instance_id()) % _synth.every != 0:
		return
	delta *= _synth.every
	var speed := _parent.linear_velocity.length()
	_rpm = lerpf(_rpm, _target_rpm(speed), 1.0 - exp(-RPM_SMOOTH * delta))
	_throttle = lerpf(_throttle, _target_throttle(), 1.0 - exp(-THROTTLE_SMOOTH * delta))
	_speed = lerpf(_speed, speed, 1.0 - exp(-SPEED_SMOOTH * delta))
	_slip = lerpf(_slip, _target_slip(), 1.0 - exp(-SLIP_SMOOTH * delta))
	_track_gear()
	_synth.update(_rpm, _throttle, _speed, _slip, _handbrake())


## Nodo del vehículo por ruta, o null si ese vehículo no lo tiene.
func _wheel(path: String) -> VehicleWheel3D:
	if _parent == null:
		return null
	return _parent.get_node_or_null(path) as VehicleWheel3D


## Drivetrain del padre si existe; `get` devuelve null cuando no hay propiedad.
func _drivetrain():
	if _parent == null:
		return null
	return _parent.get("drivetrain") if "drivetrain" in _parent else null


## Vueltas reales del motor, o estimadas con la velocidad si no hay drivetrain.
func _target_rpm(speed: float) -> float:
	var train = _drivetrain()
	if train != null:
		var value = train.get("rpm")
		if value is float or value is int:
			return float(value)
	var estimate := FALLBACK_IDLE_RPM + speed * 3.6 * FALLBACK_RPM_PER_KMH
	return clampf(estimate, FALLBACK_IDLE_RPM, FALLBACK_MAX_RPM)


## Gas aproximado desde el empuje del motor: sirve para vehículos con IA,
## cuyo mando no conocemos.
func _target_throttle() -> float:
	if _parent == null:
		return 0.0
	return clampf(absf(_parent.engine_force) / ENGINE_FORCE_FULL, 0.0, 1.0)


## Deslizamiento lateral puro del chasis en m/s. El agarre que la física le
## quita a la rueda cuenta como deslizamiento equivalente, nunca sumado.
func _target_slip() -> float:
	var lateral := absf(_parent.linear_velocity.dot(_parent.global_transform.basis.x))
	return maxf(lateral, _grip_loss() * GRIP_SLIP_SCALE)


## Fracción de agarre perdida en las ruedas traseras respecto al de fábrica.
func _grip_loss() -> float:
	var loss := 0.0
	for i in _rear.size():
		var wheel := _rear[i]
		var base := _grip_base[i] if i < _grip_base.size() else 0.0
		if wheel == null or base <= 0.01:
			continue
		loss = maxf(loss, clampf(1.0 - wheel.wheel_friction_slip / base, 0.0, 1.0))
	return loss


## Marcha actual, o 0 si el vehículo no lleva drivetrain.
func _gear() -> int:
	var train = _drivetrain()
	if train == null:
		return 0
	var value = train.get("gear")
	return int(value) if value is float or value is int else 0


## El drivetrain cambia de marcha en su propio _physics_process: comparar con
## la última vista basta para disparar la descarga del turbo.
func _track_gear() -> void:
	var gear := _gear()
	if gear > 0 and _has_gear and gear > _last_gear:
		_synth.notify_upshift()
	_has_gear = gear > 0
	_last_gear = gear


## Freno de mano: bandera del controlador si existe; si no, se deduce de un
## freno solo trasero con el vehículo rodando.
func _handbrake() -> bool:
	if _parent == null:
		return false
	var flagged = _parent.get("_handbrake") if "_handbrake" in _parent else null
	if flagged is bool:
		return flagged
	if _speed < HANDBRAKE_MIN_SPEED:
		return false
	var rear := _strongest_brake(_rear)
	var front := _strongest_brake(_front)
	return rear > HANDBRAKE_BRAKE and front >= 0.0 and front <= 0.01


## Fuerza de freno mayor del eje, o -1 si no queda ninguna rueda de ese eje.
func _strongest_brake(wheels: Array[VehicleWheel3D]) -> float:
	var value := -1.0
	for wheel in wheels:
		if wheel != null:
			value = maxf(value, wheel.brake)
	return value


## Detiene el sintetizador y lo suelta: al salir no queda ninguna capa
## sonando ni conserva streams el AudioServer.
func _exit_tree() -> void:
	if _synth != null:
		_synth.shutdown()
		_synth.queue_free()
	_synth = null
