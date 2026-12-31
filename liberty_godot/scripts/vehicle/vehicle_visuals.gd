extends Node3D
## Luces de señal de un vehículo (vehicle_signal_lights.gd). Las ruedas las giran
## VehicleWheel3D y el script de conducción. Se monta como hijo
## "VehicleVisuals" del VehicleBody3D y no crea luces ni partículas, así que
## también es inocuo en headless.

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const LightFrame := preload("res://scripts/core/light_frame.gd")
const FAR_PERIOD := 0.1

var _body: VehicleBody3D = null
var _elapsed := 0.0
var _signals := SignalLights.new()


func _ready() -> void:
	_body = get_parent() as VehicleBody3D
	if _body == null:
		return
	_signals.set_lamp_nodes(CurvedSkin.lamp_nodes(_body))
	_signals.bind(_body)


func _process(delta: float) -> void:
	_elapsed += delta
	if _body == null or not LightFrame.now():
		return
	# Congelado va a más de 55 m: las llantas ya no se dibujan y a las luces les
	# basta con 10 Hz.
	if _body.freeze and _elapsed < FAR_PERIOD:
		return
	_signals.step(_elapsed)
	_elapsed = 0.0
