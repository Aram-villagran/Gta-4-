extends Node3D
## Luces funcionales de vehículo: faros, pilotos traseros que se encienden
## al frenar, marcha atrás y torreta roja/azul intermitente en las patrullas.
## Se añade como hijo del vehículo (ver vehicle_fx.gd). Cuándo se encienden los
## pilotos lo decide vehicle_signal_lights.gd, igual que en el tráfico. La energía de
## faros y torreta sale de VehicleLightingController, que apaga las luces reales a
## más de 45 m de la cámara.

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")

const HEADLIGHT_COLOR := Color(1.0, 0.95, 0.8)
const BRAKE_COLOR := Color(1.0, 0.1, 0.08)
const BAR_RED := Color(1.0, 0.1, 0.08)
const BAR_BLUE := Color(0.15, 0.35, 1.0)
const BAR_LAMP := Vector3(0.44, 0.12, 0.24)

var _tail_materials: Array[StandardMaterial3D] = []
var _head_materials: Array[StandardMaterial3D] = []
var _head_spots: Array[SpotLight3D] = []
var _reverse_lights: Array[MeshInstance3D] = []
var _bar_red: OmniLight3D = null
var _bar_blue: OmniLight3D = null
var _controller := VehicleLightingController.new()
var _light_buf := VehicleLightingController.create_light_buffer()
var _dark := true
## Solo si este nodo monta los pilotos: los de la fábrica los lleva VehicleVisuals.
var _signals: SignalLights = null


func _ready() -> void:
	var vehicle := get_parent()
	var is_police: bool = vehicle != null and vehicle.is_in_group("police")
	# El constructor de carrocería ya monta faros, pilotos e intermitentes:
	# aquí solo faltan en el sedán del jugador y en los vehículos heredados.
	if vehicle == null or vehicle.get_node_or_null("HeadlightLeft") == null:
		_build_headlights()
		_build_taillights()
	else:
		for beam in vehicle.find_children("HeadlightBeam*", "SpotLight3D", false, false):
			_head_spots.append(beam)
	set_process(_signals != null)
	if is_police:
		make_police()
	if DayNight != null:
		DayNight.phase_changed.connect(_on_phase_changed)
		_apply_night(DayNight.is_night())
	else:
		_apply_night(true)


## Pone la torreta y la enciende. El control policial la llama con el coche ya en la
## calle: su sedán sale de la fábrica como tráfico y sin lámparas en el techo.
func make_police() -> void:
	if _bar_red != null:
		return
	_controller.configure_role(true)
	_controller.siren_active = true
	var shell := get_parent().get_node_or_null(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var roof := 0.8
	if shell != null:
		roof = (shell.transform * shell.get_aabb()).end.y + BAR_LAMP.y * 0.5
		_box(Vector3(-0.3, roof, 0.2), BAR_LAMP, _lamp(BAR_RED))
		_box(Vector3(0.3, roof, 0.2), BAR_LAMP, _lamp(BAR_BLUE))
	_bar_red = _bar_light(BAR_RED, Vector3(-0.3, roof + 0.1, 0.2))
	_bar_blue = _bar_light(BAR_BLUE, Vector3(0.3, roof + 0.1, 0.2))
	set_process(true)


func _build_headlights() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = HEADLIGHT_COLOR
	material.emission_enabled = true
	material.emission = HEADLIGHT_COLOR
	material.emission_energy_multiplier = 2.2
	_head_materials.append(material)
	for side in [-1.0, 1.0]:
		var pos := Vector3(0.62 * side, 0.02, -2.02)
		_box(pos, Vector3(0.24, 0.1, 0.05), material)
		var light := SpotLight3D.new()
		light.light_color = HEADLIGHT_COLOR
		light.light_energy = 3.0
		light.spot_range = 34.0
		light.spot_angle = 30.0
		light.shadow_enabled = false
		light.position = Vector3(0.62 * side, 0.06, -2.05)
		add_child(light)
		_head_spots.append(light)


func _build_taillights() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.35, 0.02, 0.02)
	material.emission_enabled = true
	material.emission = BRAKE_COLOR
	material.emission_energy_multiplier = SignalLights.TAIL_IDLE
	_tail_materials.append(material)
	_signals = SignalLights.new()
	_signals.set_lamps(material)
	_signals.bind(get_parent() as VehicleBody3D)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.68 * side, 0.02, 2.02), Vector3(0.26, 0.1, 0.05), material)

		var reverse := StandardMaterial3D.new()
		reverse.albedo_color = Color(0.9, 0.9, 0.85)
		reverse.emission_enabled = true
		reverse.emission = Color(1.0, 0.98, 0.9)
		reverse.emission_energy_multiplier = 1.8
		var mesh := _box(Vector3(0.45 * side, 0.0, 2.02), Vector3(0.12, 0.08, 0.05), reverse)
		mesh.visible = false
		_reverse_lights.append(mesh)


func _bar_light(color: Color, at: Vector3) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 12.0
	light.shadow_enabled = false
	light.position = at
	light.visible = false
	add_child(light)
	return light


func _lamp(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.5
	return material


func _on_phase_changed(dark: bool) -> void:
	_apply_night(dark)


## Los faros blancos solo lucen de noche, de día quedan apagados.
func _apply_night(dark: bool) -> void:
	_dark = dark
	if get_parent() != null and get_parent().is_in_group(&"wrecks"):
		return
	for light in _head_spots:
		light.visible = dark
	for material in _head_materials:
		material.emission_energy_multiplier = 2.2 if dark else 0.3


func _process(delta: float) -> void:
	if _signals != null:
		_signals.step(delta)
		for mesh in _reverse_lights:
			mesh.visible = _signals.reversing
		_controller.braking = _signals.braking
	_controller.headlights_enabled = _dark
	_controller.step_lights(_light_buf, delta, _camera_distance_sq())
	var near := _light_buf[VehicleLightingController.LightIdx.ALLOW_DYNAMIC_LIGHT] > 0.5
	for light in _head_spots:
		_glow(light, _light_buf[VehicleLightingController.LightIdx.HEADLIGHT_ENERGY], near)
	if _bar_red != null:
		_glow(_bar_red, _light_buf[VehicleLightingController.LightIdx.SIREN_RED_ENERGY], near)
		_glow(_bar_blue, _light_buf[VehicleLightingController.LightIdx.SIREN_BLUE_ENERGY], near)


## Sin cámara (pruebas) cuenta como cerca.
func _camera_distance_sq() -> float:
	var camera := get_viewport().get_camera_3d()
	return 0.0 if camera == null \
		else global_position.distance_squared_to(camera.global_position)


func _glow(light: Light3D, energy: float, near: bool) -> void:
	light.visible = near and energy > 0.0
	if light.visible and light.light_energy != energy:
		light.light_energy = energy


func _box(pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance
