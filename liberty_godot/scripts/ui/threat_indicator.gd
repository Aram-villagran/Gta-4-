extends Control
## Indicador táctico minimalista: arco junto al minimapa con la presión policial.
## Se oculta por completo en calma y solo deja micro-etiquetas cuando importa:
## el Código de Despacho vigente y, debajo, si hay un testigo o ya no te ven.

const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const Dispatch := preload("res://scripts/police/dispatch_response_solver.gd")

const START_ANGLE := PI * 0.75
const SWEEP := PI * 1.5
const RADIUS := 15.0
const LINE_WIDTH := 2.5
const NOTCHES: Array[float] = [15.0, 40.0, 70.0, 90.0]
const LABEL_SIZE := 10
## Un avistamiento más reciente que esto cuenta como contacto visual.
const SEEN_WINDOW := 1.5

var _time := 0.0
var _witness = null
var _last_threat := -1
var _last_state := ""
var _last_flags := -1
## Texto del código: solo se rehace cuando cambian el nivel o el contacto.
var _status := ""
var _status_key := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	_time += delta
	var threat: float = WantedManager.threat
	var state := WantedManager.threat_state()
	var calling := _witness_calling()
	var flags := 1 if calling else 0
	if threat > 0.0 and WantedManager.unseen_for() > ThreatRules.GRACE:
		flags |= 2
	var step := roundi(threat * 2.0)
	if step != _last_threat or state != _last_state or flags != _last_flags:
		_last_threat = step
		_last_state = state
		_last_flags = flags
		queue_redraw()
	_refresh_status()
	var shown := WantedManager.stars > 0 or calling
	if shown != visible:
		visible = shown
		queue_redraw()
	# El pulso de lockdown se anima con modulate: sin un redibujo por frame.
	if state == ThreatRules.STATE_LOCKDOWN:
		modulate.a = 0.7 + 0.3 * sin(_time * TAU)
	elif modulate.a != 1.0:
		modulate.a = 1.0


func _refresh_status() -> void:
	var code := WantedManager.stars
	var seen := WantedManager.unseen_for() <= SEEN_WINDOW
	var key := code * 2 + int(seen)
	if key == _status_key:
		return
	_status_key = key
	_status = Dispatch.format_hud_status(code, seen)
	queue_redraw()


func _draw() -> void:
	var threat: float = WantedManager.threat
	var calling := _witness_calling()
	var state := WantedManager.threat_state()
	var color := _state_color(state)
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
	_draw_label(_status, center.y - 2.0, color)
	_draw_label(text, center.y + 11.0, color)


func _draw_label(text: String, baseline: float, color: Color) -> void:
	var font := get_theme_default_font()
	if text != "" and font != null:
		draw_string(font, Vector2(RADIUS * 2.0 + 8.0, baseline), text,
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
