extends Node3D
## Luces funcionales de vehículo: faros, pilotos traseros que se encienden
## al frenar, marcha atrás y torreta roja/azul intermitente en las patrullas.
## Se añade como hijo del vehículo (ver vehicle_fx.gd). Cuándo se encienden los
## pilotos lo decide vehicle_signal_lights.gd, igual que en el tráfico.

const SignalLights := preload("res://scripts/vehicle/vehicle_signal_lights.gd")

const HEADLIGHT_COLOR := Color(1.0, 0.95, 0.8)
const BRAKE_COLOR := Color(1.0, 0.1, 0.08)

var _tail_materials: Array[StandardMaterial3D] = []
var _head_materials: Array[StandardMaterial3D] = []
var _head_spots: Array[SpotLight3D] = []
var _reverse_lights: Array[MeshInstance3D] = []
var _bar_red: OmniLight3D = null
var _bar_blue: OmniLight3D = null
var _flash_timer := 0.0
var _red_on := true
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
	if is_police:
		_build_lightbar()
	set_process(is_police or _signals != null)
	if DayNight != null:
		DayNight.phase_changed.connect(_on_phase_changed)
		_apply_night(DayNight.is_night())
	else:
		_apply_night(true)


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


func _build_lightbar() -> void:
	_bar_red = OmniLight3D.new()
	_bar_red.light_color = Color(1.0, 0.1, 0.08)
	_bar_red.light_energy = 4.0
	_bar_red.omni_range = 12.0
	_bar_red.shadow_enabled = false
	_bar_red.position = Vector3(-0.3, 0.8, 0.2)
	add_child(_bar_red)

	_bar_blue = OmniLight3D.new()
	_bar_blue.light_color = Color(0.15, 0.35, 1.0)
	_bar_blue.light_energy = 4.0
	_bar_blue.omni_range = 12.0
	_bar_blue.shadow_enabled = false
	_bar_blue.position = Vector3(0.3, 0.8, 0.2)
	add_child(_bar_blue)


func _on_phase_changed(dark: bool) -> void:
	_apply_night(dark)


## Los faros blancos solo lucen de noche; de día quedan apagados.
func _apply_night(dark: bool) -> void:
	for light in _head_spots:
		light.visible = dark
	for material in _head_materials:
		material.emission_energy_multiplier = 2.2 if dark else 0.3


func _process(delta: float) -> void:
	if _signals != null:
		_signals.step(delta)
		for mesh in _reverse_lights:
			mesh.visible = _signals.reversing
	if _bar_red == null:
		return
	_flash_timer += delta
	if _flash_timer >= 0.16:
		_flash_timer = 0.0
		_red_on = not _red_on
	_bar_red.visible = _red_on
	_bar_blue.visible = not _red_on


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
