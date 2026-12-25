extends Node3D
## Animación visual de un vehículo de tráfico: giro de las ruedas, dirección
## de las delanteras y luces de señal (vehicle_signal_lights.gd). Se monta
## como hijo "VehicleVisuals" del VehicleBody3D y solo modula materiales ya
## construidos por vehicle_body_builder.gd: no crea luces ni partículas, así
## que también es inocuo en headless. Las lentes viven fundidas en la malla de
## la carrocería, así que recibe sus materiales por configure().

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const WHEELS := [
	["WheelFrontLeft", true], ["WheelFrontRight", true],
	["WheelRearLeft", false], ["WheelRearRight", false],
]

var _body: VehicleBody3D = null
var _wheels: Array[VehicleWheel3D] = []
var _visuals: Array[Node3D] = []
var _steering: Array[bool] = []
var _radius := 0.33
var _spin := 0.0
var _signals := SignalLights.new()


## Materiales emisivos de la zaga; los comparte con la carrocería fundida.
func configure(tail: StandardMaterial3D, reverse: StandardMaterial3D,
		indicator_left: StandardMaterial3D,
		indicator_right: StandardMaterial3D) -> void:
	_signals.set_lamps(tail, reverse, indicator_left, indicator_right)


func _ready() -> void:
	_body = get_parent() as VehicleBody3D
	if _body == null:
		return
	_collect_wheels()
	_signals.bind(_body)


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	_signals.step(delta)
	# Sin física propia (nivel lejano de SimDirector, chatarra) las ruedas no giran.
	if not _body.is_physics_processing():
		return
	var speed: float = _body.linear_velocity.dot(-_body.global_transform.basis.z)
	_spin -= speed / _radius * delta
	for i in _visuals.size():
		var visual := _visuals[i]
		if visual == null:
			continue
		var yaw := 0.0
		if _steering[i]:
			yaw = _wheels[i].steering
		visual.transform = Transform3D(
			Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _spin),
			visual.transform.origin)


func _collect_wheels() -> void:
	for entry in WHEELS:
		var wheel := _body.get_node_or_null(entry[0]) as VehicleWheel3D
		if wheel == null:
			continue
		_wheels.append(wheel)
		_visuals.append(wheel.get_node_or_null("VisualTire") as Node3D)
		_steering.append(bool(entry[1]))
	if not _wheels.is_empty():
		_radius = _wheels[0].wheel_radius
