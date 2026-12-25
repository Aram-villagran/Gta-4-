extends CanvasLayer
## Consola de trucos (F1 o ~): invocar vehículos, rellenar munición, subir o
## bajar estrellas y activar gravedad baja. Mientras está abierta bloquea la
## entrada de juego mediante `GlobalSignals.ui_blocking`.

const SEDAN_SCENE := preload("res://scenes/vehicle/sedan.tscn")
const PATROL_SCENE := preload("res://scenes/police/police_patrol.tscn")
const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")

const LOW_GRAVITY := 2.5
const NORMAL_GRAVITY := 9.8
const SPAWN_DISTANCE := 7.0

var _open := false
var _low_gravity := false
var _restore_capture := true
var _panel: PanelContainer = null
var _input: LineEdit = null
var _log: RichTextLabel = null
var _k9_check: CheckButton = null


func _ready() -> void:
	layer = 3
	_build_ui()
	_log_line("[color=#8fd0ff]Consola de trucos[/color] — escribe [b]help[/b] para ver los comandos.")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key == KEY_F1 or key == KEY_QUOTELEFT:
			_toggle()
			get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _open


func _exit_tree() -> void:
	if _open:
		_open = false
		GlobalSignals.pop_ui_block()


func _toggle() -> void:
	_open = not _open
	_panel.visible = _open
	if _open:
		GlobalSignals.push_ui_block()
		_restore_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_input.text = ""
		_input.grab_focus()
	else:
		GlobalSignals.pop_ui_block()
		_input.release_focus()
		if _restore_capture and not GlobalSignals.is_ui_blocking():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_submit(text: String) -> void:
	_input.text = ""
	var command := text.strip_edges()
	if command != "":
		_log_line("> " + command)
		_log_line(execute(command))
	_input.grab_focus()


## Ejecuta un comando y devuelve el texto de respuesta (también lo usan las pruebas).
func execute(raw: String) -> String:
	var parts := raw.to_lower().strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	match parts[0]:
		"car", "carro", "coche":
			return _spawn(SEDAN_SCENE, "Sedán invocado a tu lado.")
		"patrol", "patrulla", "poli":
			return _spawn(PATROL_SCENE, "Patrulla invocada.")
		"tow", "grua", "grúa":
			return _spawn_tow()
		"ammo", "municion", "munición":
			return _refill_ammo()
		"codigo", "código", "stars", "estrellas":
			return _change_stars(parts)
		"gravity", "gravedad":
			return _toggle_gravity()
		"pulse", "pulso", "gravitygun":
			return _unlock_pulse()
		"k9", "canes", "perros":
			return _toggle_k9()
		"weather", "clima", "tormenta":
			return _toggle_weather()
		"mayhem", "frenesi", "frenesí":
			return _toggle_mayhem()
		"records", "record", "récords":
			return RecordsManager.summary()
		"sens", "sensibilidad":
			return _set_sensitivity(parts)
		"help", "ayuda":
			return "Comandos: car · patrol · tow · ammo · pulse · k9 · weather · mayhem · records · sens 0.0022 · codigo +1 | -1 | 0-6 · gravity"
		"clear", "limpiar":
			_log.clear()
			return ""
	return "Comando desconocido: %s" % parts[0]


func _spawn(scene: PackedScene, success: String) -> String:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return "No hay jugador en la escena."
	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	var forward: Vector3 = -player.global_transform.basis.z
	var spawn_pos: Vector3 = player.global_position + forward * SPAWN_DISTANCE + Vector3.UP * 1.2
	var vehicle = scene.instantiate()
	root.add_child(vehicle)
	vehicle.global_position = spawn_pos
	vehicle.global_rotation = Vector3(0.0, player.global_rotation.y, 0.0)
	return success


func _refill_ammo() -> String:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return "No hay jugador en la escena."
	var weapons = player.get_node_or_null("WeaponSystem")
	if weapons == null or not weapons.has_method("refill_ammo"):
		return "El jugador no tiene sistema de armas."
	weapons.refill_ammo()
	return "Munición al máximo."


func _system(module_name: String) -> Node:
	return get_parent().get_node_or_null("Slice7World/" + module_name)


func _toggle_weather() -> String:
	var weather = _system("WeatherSystem")
	if weather == null:
		return "El clima dinámico no está activo."
	if weather.is_storming():
		weather.set_storm(false)
		return "La tormenta amaina."
	weather.force_storm()
	return "¡Tormenta! Lluvia, asfalto brillante y menos agarre."


func _toggle_mayhem() -> String:
	var mayhem = _system("MayhemMode")
	if mayhem == null:
		return "El modo frenesí no está activo."
	if mayhem.is_active():
		mayhem.end_mayhem()
		return "Frenesí terminado."
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return "No hay jugador en la escena."
	return mayhem.collect(player)


## Sensibilidad del ratón (rad/px): `sens 0.0022`; sin valor, la muestra.
func _set_sensitivity(parts: PackedStringArray) -> String:
	if parts.size() >= 2:
		MouseLook.set_sensitivity(parts[1].to_float())
	return "Sensibilidad: %.4f rad/px" % MouseLook.pitch


func _change_stars(parts: PackedStringArray) -> String:
	if parts.size() < 2:
		return "Código de despacho actual: %d" % WantedManager.stars
	var argument := parts[1]
	var level := WantedManager.stars
	if argument.begins_with("+") or argument.begins_with("-"):
		var delta := argument.to_int()
		level += delta if delta != 0 else 1
	else:
		level = argument.to_int()
	WantedManager.set_stars(level)
	return "Código de despacho: %d" % WantedManager.stars


func _spawn_tow() -> String:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return "No hay jugador en la escena."
	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	var truck := TrafficFactory.create("tow")
	var forward: Vector3 = -player.global_transform.basis.z
	root.add_child(truck)
	truck.global_position = player.global_position + forward * SPAWN_DISTANCE + Vector3.UP * 1.4
	truck.global_rotation = Vector3(0.0, player.global_rotation.y, 0.0)
	return "Grúa invocada. G engancha el auto o barril que lleves detrás."


func _toggle_gravity() -> String:
	_low_gravity = not _low_gravity
	var value := LOW_GRAVITY if _low_gravity else NORMAL_GRAVITY
	var space := get_viewport().get_world_3d().space
	PhysicsServer3D.area_set_param(space, PhysicsServer3D.AREA_PARAM_GRAVITY, value)
	var player = get_tree().get_first_node_in_group("player")
	if player != null:
		player.set("_gravity", value)
	return "Gravedad baja activada." if _low_gravity else "Gravedad normal restaurada."


func _unlock_pulse() -> String:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return "No hay jugador en la escena."
	var weapons = player.get_node_or_null("WeaponSystem")
	if weapons == null or not weapons.has_method("unlock_gravity"):
		return "El jugador no tiene sistema de armas."
	weapons.unlock_gravity()
	return "Cañón de Pulso Gravitacional desbloqueado (tecla 8)."


## Interruptor de las unidades caninas: con K-9 activo, la escalada policial
## despliega perros desde 3 estrellas.
func _toggle_k9() -> String:
	GlobalSignals.k9_enabled = not GlobalSignals.k9_enabled
	if _k9_check != null:
		_k9_check.button_pressed = GlobalSignals.k9_enabled
	if GlobalSignals.k9_enabled:
		return "Unidades K-9 activas: los perros saldrán desde el Código 3."
	return "Unidades K-9 desactivadas."


func _on_k9_toggled(pressed: bool) -> void:
	GlobalSignals.k9_enabled = pressed
	_log_line("Unidades K-9 activas." if pressed else "Unidades K-9 desactivadas.")


func _log_line(text: String) -> void:
	if text == "" or _log == null:
		return
	_log.append_text(text + "\n")


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 24.0
	_panel.offset_top = -250.0
	_panel.offset_right = -24.0
	_panel.offset_bottom = -24.0
	add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	_log = RichTextLabel.new()
	_log.name = "Log"
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)

	_input = LineEdit.new()
	_input.name = "Input"
	_input.placeholder_text = "car · patrol · ammo · sens 0.0022 · codigo +1 · k9 · gravity · help"
	_input.text_submitted.connect(_on_submit)
	box.add_child(_input)

	_k9_check = CheckButton.new()
	_k9_check.name = "K9Toggle"
	_k9_check.text = "Unidades K-9 activas"
	_k9_check.button_pressed = GlobalSignals.k9_enabled
	_k9_check.toggled.connect(_on_k9_toggled)
	box.add_child(_k9_check)
