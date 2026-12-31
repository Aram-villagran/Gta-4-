extends Node3D
## Lo que se ve de un encargo: un rótulo propio arriba al centro y las balizas de
## los destinos, que también salen en el minimapa. Todo se construye una vez y
## solo se toca cuando algo cambia.

## Por debajo de la franja de 24-52 px que usan los contratos callejeros.
const LABEL_TOP := 64.0
const NOTICE_TIME := 7.0
const BEACONS := 4
const BEAM_HEIGHT := 16.0
const BEAM_RADIUS := 0.55
const MARK_COLOR := Color(1.0, 0.86, 0.2)

var _label: Label = null
var _objective := ""
var _shown := Vector4i.ZERO
var _notice := ""
var _notice_left := 0.0
var _beacons: Array[Node3D] = []


func _ready() -> void:
	_build_label()
	var beam := CylinderMesh.new()
	beam.top_radius = BEAM_RADIUS
	beam.bottom_radius = BEAM_RADIUS
	beam.height = BEAM_HEIGHT
	beam.radial_segments = 16
	beam.material = _beam_material()
	var crate := BoxMesh.new()
	crate.size = Vector3.ONE * 0.8
	crate.material = PbrMaterials.wood()
	for i in BEACONS:
		_beacons.append(_build_beacon(beam, crate))


func _build_label() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ContactUI"
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = LABEL_TOP
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)


## Luz de baliza sin sombreado: se lee igual de día y de noche.
func _beam_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(MARK_COLOR, 0.12)
	return material


func _build_beacon(beam: Mesh, crate: Mesh) -> Node3D:
	var root := Node3D.new()
	root.visible = false
	root.set_meta(&"map_color", MARK_COLOR)
	root.set_meta(&"map_label", "Destino")
	add_child(root)
	var column := MeshInstance3D.new()
	column.mesh = beam
	column.position.y = BEAM_HEIGHT * 0.5
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(column)
	var box := MeshInstance3D.new()
	box.name = "Crate"
	box.mesh = crate
	box.position.y = 0.4
	root.add_child(box)
	var tag := Label3D.new()
	tag.name = "Tag"
	# El objetivo ya se lee en el HUD y el minimapa: el texto no flota en la calle.
	tag.visible = false
	tag.font_size = 64
	tag.pixel_size = 0.012
	tag.outline_size = 14
	tag.modulate = MARK_COLOR
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 4.0
	root.add_child(tag)
	return root


## Coloca (o mueve) una baliza y la muestra en el mundo y en el minimapa.
func mark(index: int, at: Vector3, tag: String, with_crate := false) -> void:
	var beacon := _beacons[index]
	beacon.global_position = at
	(beacon.get_node(^"Tag") as Label3D).text = tag
	(beacon.get_node(^"Crate") as Node3D).visible = with_crate
	beacon.visible = true
	beacon.add_to_group(&"map_markers")


## Apaga las balizas desde `first`.
func unmark(first := 0) -> void:
	for i in range(first, BEACONS):
		_beacons[i].visible = false
		_beacons[i].remove_from_group(&"map_markers")


## Objetivo del paso en curso. Se redacta solo si cambia el paso, el segundo o lo
## que falta, no en cada lectura.
func progress(who: String, mission: Dictionary, step: int, time_left: float, held: float,
		left: int) -> void:
	var now := Vector4i(step + 1, ceili(time_left), floori(held), left)
	if now == _shown:
		return
	_shown = now
	var current: Dictionary = mission["steps"][step]
	var text: String = current["text"]
	var stops: int = current.get("stops", []).size()
	if stops > 1:
		text += " (%d/%d)" % [stops - left, stops]
	if current.has("hold"):
		text += " (%d/%d s)" % [now.z, current["hold"]]
	if mission.has("time"):
		text += " · %d:%02d" % [now.y / 60, now.y % 60]
	_objective = "%s · %s\n%s\nRetroceso: abandonar" % [who, mission["title"], text]
	_render()


func clear() -> void:
	unmark()
	_shown = Vector4i.ZERO
	_objective = ""
	_render()


## Aviso de unos segundos por encima del objetivo.
func say(text: String) -> void:
	if text == "":
		return
	_notice = text
	_notice_left = NOTICE_TIME
	_render()


func tick(delta: float) -> void:
	if _notice_left <= 0.0:
		return
	_notice_left -= delta
	if _notice_left <= 0.0:
		_notice = ""
		_render()


func _render() -> void:
	_label.text = "%s\n%s" % [_notice, _objective] if _notice != "" and _objective != "" \
		else _notice + _objective


## Texto en pantalla y destinos encendidos, para la suite.
func text() -> String:
	return _label.text


func marks() -> int:
	var lit := 0
	for beacon in _beacons:
		if beacon.visible and beacon.is_in_group(&"map_markers"):
			lit += 1
	return lit
