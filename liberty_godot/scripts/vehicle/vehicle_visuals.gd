extends Node3D
## Animación visual de un vehículo: giro de las ruedas mientras va congelado en
## la burbuja de física y luces de señal (vehicle_signal_lights.gd). Con física
## propia, VehicleWheel3D ya gira y dirige su nodo. Se monta como hijo
## "VehicleVisuals" del VehicleBody3D y no crea luces ni partículas, así que
## también es inocuo en headless.

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const TIRES: Array[NodePath] = [^"WheelFrontLeft/Tire", ^"WheelFrontRight/Tire",
	^"WheelRearLeft/Tire", ^"WheelRearRight/Tire"]

var _body: VehicleBody3D = null
var _tires: Array[Node3D] = []
var _radius := 0.33
var _signals := SignalLights.new()


func _ready() -> void:
	_body = get_parent() as VehicleBody3D
	if _body == null:
		return
	for path in TIRES:
		var tire := _body.get_node_or_null(path) as Node3D
		if tire != null:
			_tires.append(tire)
			_radius = (tire.get_parent() as VehicleWheel3D).wheel_radius
	_signals.set_lamp_nodes(CurvedSkin.lamp_nodes(_body))
	_signals.bind(_body)


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	_signals.step(delta)
	# Sin conducción propia (nivel lejano de SimDirector, chatarra) no ruedan.
	if not _body.freeze or not _body.is_physics_processing():
		return
	var turn := _body.linear_velocity.dot(-_body.global_transform.basis.z) / _radius * delta
	for tire in _tires:
		tire.rotate_object_local(Vector3.UP, turn)
