extends CanvasLayer
## Menú de calidad gráfica (F2): Baja, Media y Alta, al estilo de la consola de
## trucos. La tabla vive en graphics_presets.gd, aquí solo hay interfaz, entrada
## y persistencia, más el cambio de ventana (F11). En herramientas y tests no se activa ni aplica nada.

const Presets := preload("res://scripts/core/graphics_presets.gd")
const TITLES := {"baja": "Baja", "media": "Media", "alta": "Alta"}
const ACCENT := Color(0.62, 0.82, 1)
const TEXT := Color(0.82, 0.86, 0.92)
const GOLD := Color(1.0, 0.86, 0.55)

var _veil: ColorRect = null
var _buttons: Dictionary = {}
var _current := Presets.DEFAULT
var _open := false
var _interactive := false
var _prev_mouse := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 2
	# En perf_probe, capture_views y tests la escena se cuelga de root sin ser
	# current_scene: el menú no debe tocar sus ajustes ni guardar nada.
	_interactive = (get_tree().current_scene == get_parent()
		and DisplayServer.get_name() != "headless")
	if not _interactive:
		set_process_unhandled_input(false)
		return
	# Exclusiva ahorra 0.5 ms por cuadro. Las herramientas (--script) eligen su propia ventana.
	if get_tree().get_script() == null and not Engine.is_embedded_in_editor():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	_current = Presets.load_id()
	_build_ui()
	Presets.apply(get_tree(), get_viewport(), _current)
	_refresh()


func _build_ui() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(0.0, 0.0, 0.0, 0.45)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.visible = false
	add_child(_veil)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.custom_minimum_size = Vector2(420.0, 250.0)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_label("CALIDAD GRÁFICA", 26, GOLD))
	box.add_child(_label("Alta es el aspecto original con todas las luces.", 15, TEXT))
	for id in Presets.IDS:
		var button := Button.new()
		button.text = TITLES[id]
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.pressed.connect(_pick.bind(id))
		box.add_child(button)
		_buttons[id] = button
	box.add_child(_label("F2 o Esc: cerrar. F11: ventana o pantalla completa", 14, TEXT))


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.05, 0.88)
	style.border_color = Color(0.72, 0.8, 0.92, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(20.0)
	return style


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _exit_tree() -> void:
	if _open:
		_open = false
		GlobalSignals.pop_ui_block()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo or not event.pressed:
		return
	var key := (event as InputEventKey).physical_keycode
	if key == KEY_F11:
		var full := DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full
				else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	elif key == KEY_F2 or (_open and key == KEY_ESCAPE):
		# Con la consola de trucos abierta no se pisa su panel.
		if not _open and GlobalSignals.is_ui_blocking():
			return
		_toggle()
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	_open = not _open
	_veil.visible = _open
	if _open:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GlobalSignals.push_ui_block()
		(_buttons[_current] as Button).grab_focus()
	else:
		GlobalSignals.pop_ui_block()
		if not GlobalSignals.is_ui_blocking():
			Input.set_mouse_mode(_prev_mouse)


func _pick(id: String) -> void:
	_current = id
	Presets.apply(get_tree(), get_viewport(), id)
	Presets.save_id(id)
	_refresh()


func _refresh() -> void:
	for id in _buttons:
		var button: Button = _buttons[id]
		var color := ACCENT if id == _current else TEXT
		button.add_theme_color_override("font_color", color)
		button.add_theme_color_override("font_hover_color", ACCENT)
