extends RefCounted
## Piezas del HUD que se construyen por código una sola vez al arrancar.

const ThreatIndicator := preload("res://scripts/ui/threat_indicator.gd")


## Letrero rojo centrado que aparece entre la muerte y la reaparición.
static func eliminated(parent: Node) -> Control:
	var root := Control.new()
	root.name = "Eliminated"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	parent.add_child(root)
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(0.22, 0.0, 0.0, 0.32)
	root.add_child(veil)
	var title := _title("ELIMINADO", 84, Color(0.85, 0.06, 0.06), 14)
	title.offset_top = -40.0
	root.add_child(title)
	var subtitle := _title("Reapareciendo en el hospital...", 24, Color(0.95, 0.75, 0.75), 6)
	subtitle.offset_top = 90.0
	root.add_child(subtitle)
	return root


static func _title(text: String, font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.text = text
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", outline)
	return label


## Arco táctico acoplado al minimapa. Sustituye a las estrellas arcade.
static func threat_indicator(parent: Node) -> void:
	var indicator := ThreatIndicator.new()
	indicator.name = "ThreatIndicator"
	indicator.anchor_top = 1.0
	indicator.anchor_bottom = 1.0
	indicator.offset_left = 216.0
	indicator.offset_top = -204.0
	indicator.offset_right = 376.0
	indicator.offset_bottom = -164.0
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(indicator)
