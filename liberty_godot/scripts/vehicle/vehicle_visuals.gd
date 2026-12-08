extends Node3D
## Animación visual de un vehículo de tráfico: giro de las ruedas, dirección
## de las delanteras, luces de freno, marcha atrás e intermitentes. Se monta
## como hijo "VehicleVisuals" del VehicleBody3D y solo modula materiales ya
## construidos por vehicle_body_builder.gd: no crea luces ni partículas, así
## que también es inocuo en headless.

const WHEELS := [
	["WheelFrontLeft", true], ["WheelFrontRight", true],
	["WheelRearLeft", false], ["WheelRearRight", false],
]
const TAILLIGHT_IDLE := 0.6
const TAILLIGHT_BRAKE := 3.5
const REVERSE_ENERGY := 2.4
const INDICATOR_ENERGY := 3.0
const STEER_THRESHOLD := 0.35
const BRAKE_THRESHOLD := 0.5
const BODY_BRAKE_THRESHOLD := 40.0
const REVERSE_SPEED := -0.4
const BLINK_HZ := 2.4

var _body: VehicleBody3D = null
var _wheels: Array[VehicleWheel3D] = []
var _visuals: Array[Node3D] = []
var _steering: Array[bool] = []
var _rear: Array[VehicleWheel3D] = []
var _radius := 0.33
var _spin := 0.0
var _blink := 0.0
var _tail: Array[StandardMaterial3D] = []
var _reverse: Array[StandardMaterial3D] = []
var _indicator_left: StandardMaterial3D = null
var _indicator_right: StandardMaterial3D = null


func _ready() -> void:
	_body = get_parent() as VehicleBody3D
	if _body == null:
		return
	_collect_wheels()
	_tail = _materials(["TailLightLeft", "TailLightRight"])
	_reverse = _materials(["ReverseLightLeft", "ReverseLightRight"])
	_indicator_left = _material("IndicatorLeft")
	_indicator_right = _material("IndicatorRight")


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	var speed: float = _body.linear_velocity.dot(-_body.global_transform.basis.z)
	_spin -= speed / _radius * delta
	var steer := 0.0
	for i in _visuals.size():
		var visual := _visuals[i]
		if visual == null:
			continue
		var yaw := 0.0
		if _steering[i]:
			yaw = _wheels[i].steering
			if absf(yaw) > absf(steer):
				steer = yaw
		visual.transform = Transform3D(
			Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _spin),
			visual.transform.origin)
	_update_lights(speed, steer, delta)


func _collect_wheels() -> void:
	for entry in WHEELS:
		var wheel := _body.get_node_or_null(entry[0]) as VehicleWheel3D
		if wheel == null:
			continue
		_wheels.append(wheel)
		_visuals.append(wheel.get_node_or_null("VisualTire") as Node3D)
		_steering.append(bool(entry[1]))
		if not entry[1]:
			_rear.append(wheel)
	if not _wheels.is_empty():
		_radius = _wheels[0].wheel_radius


## Freno efectivo: ruedas traseras, freno del cuerpo o bandera de la IA.
func _brake_force() -> float:
	var force: float = _body.brake
	for wheel in _rear:
		force = maxf(force, wheel.brake)
	if _body.get("_braking") == true:
		force = maxf(force, BODY_BRAKE_THRESHOLD)
	return force


func _update_lights(speed: float, steer: float, delta: float) -> void:
	var braking := _brake_force() > BRAKE_THRESHOLD
	for material in _tail:
		material.emission_energy_multiplier = TAILLIGHT_BRAKE if braking else TAILLIGHT_IDLE
	var reversing: bool = speed < REVERSE_SPEED
	if not reversing and "reversing" in _body:
		reversing = _body.get("reversing") == true
	for material in _reverse:
		material.emission_energy_multiplier = REVERSE_ENERGY if reversing else 0.0
	_blink = fmod(_blink + delta, 1.0 / BLINK_HZ)
	var lit := absf(steer) > STEER_THRESHOLD and _blink < 0.5 / BLINK_HZ
	_set_indicator(_indicator_left, lit and steer > 0.0)
	_set_indicator(_indicator_right, lit and steer < 0.0)


func _set_indicator(material: StandardMaterial3D, lit: bool) -> void:
	if material != null:
		material.emission_energy_multiplier = INDICATOR_ENERGY if lit else 0.0


func _material(node_name: String) -> StandardMaterial3D:
	var instance := _body.get_node_or_null(node_name) as MeshInstance3D
	if instance == null or instance.mesh == null:
		return null
	var primitive := instance.mesh as PrimitiveMesh
	if primitive == null:
		return null
	return primitive.material as StandardMaterial3D


func _materials(names: Array) -> Array[StandardMaterial3D]:
	var found: Array[StandardMaterial3D] = []
	for node_name in names:
		var material := _material(node_name)
		if material != null:
			found.append(material)
	return found
