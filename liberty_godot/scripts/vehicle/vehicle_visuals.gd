extends Node3D
## Luces de señal de un vehículo (vehicle_signal_lights.gd). Las ruedas las giran
## VehicleWheel3D y el script de conducción. Se monta como hijo
## "VehicleVisuals" del VehicleBody3D y no crea luces ni partículas, así que
## también es inocuo en headless.

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const FAR_EVERY := 6

var _body: VehicleBody3D = null
var _signals := SignalLights.new()


func _ready() -> void:
	_body = get_parent() as VehicleBody3D
	if _body == null:
		return
	_signals.set_lamp_nodes(CurvedSkin.lamp_nodes(_body))
	_signals.bind(_body)


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	if not _body.freeze:
		_signals.step(delta)
		return
	# Congelado va a más de 55 m: las llantas ya no se dibujan y a las luces les
	# basta con 10 Hz.
	if (Engine.get_physics_frames() + get_instance_id()) % FAR_EVERY == 0:
		_signals.step(delta * FAR_EVERY)
