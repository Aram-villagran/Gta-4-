extends Control
## Indicador táctico minimalista: arco junto al minimapa con la presión policial.
## Se oculta por completo en calma y solo deja micro-etiquetas cuando importa.

const ThreatRules := preload("res://scripts/police/threat_rules.gd")

const START_ANGLE := PI * 0.75
const SWEEP := PI * 1.5
const RADIUS := 15.0
const LINE_WIDTH := 2.5
const NOTCHES: Array[float] = [15.0, 40.0, 70.0, 90.0]
const LABEL_SIZE := 10

var _time := 0.0
var _witness = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	_time += delta
	visible = WantedManager.threat >= 15.0 or _witness_calling()
	queue_redraw()


func _draw() -> void:
	var threat: float = WantedManager.threat
	var calling := _witness_calling()
	var state := WantedManager.threat_state()
	var color := _state_color(state)
	if state == ThreatRules.STATE_LOCKDOWN:
		# Pulso suave de 1 Hz; no cambia tamaño ni posición.
		color.a = 0.7 + 0.3 * sin(_time * TAU)
	var center := Vector2(RADIUS + 6.0, size.y * 0.5)
	var track := color
	track.a = 0.22
	draw_arc(center, RADIUS, START_ANGLE, START_ANGLE + SWEEP, 40, track,
		LINE_WIDTH, true)
	for threshold in NOTCHES:
		var angle := START_ANGLE + SWEEP * (threshold / 100.0)
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(center + dir * (RADIUS - 4.0), center + dir * (RADIUS + 3.0),
			track, 1.2, true)
	var ratio := clampf(threat / 100.0, 0.0, 1.0)
	if ratio > 0.0:
		draw_arc(center, RADIUS, START_ANGLE, START_ANGLE + SWEEP * ratio, 40,
			color, LINE_WIDTH, true)
	var text := ""
	if calling:
		text = "TESTIGO REPORTANDO"
	elif threat > 0.0 and WantedManager.unseen_for() > ThreatRules.GRACE:
		text = "OCULTO"
	var font := get_theme_default_font()
	if text != "" and font != null:
		draw_string(font, Vector2(RADIUS * 2.0 + 8.0, center.y + 4.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE, color)


func _state_color(state: String) -> Color:
	match state:
		"INFRACTION": return Color("#E6C84A")
		"DISRUPTION": return Color("#F08A3C")
		"HOSTILE": return Color("#E04848")
		"LOCKDOWN": return Color("#B03AE0")
	return Color(0.82, 0.84, 0.88, 0.7)


func _witness_calling() -> bool:
	if _witness == null or not is_instance_valid(_witness):
		_witness = get_tree().root.find_child("WitnessSystem", true, false)
	return _witness != null and _witness.has_method("is_calling") \
		and bool(_witness.call("is_calling"))
