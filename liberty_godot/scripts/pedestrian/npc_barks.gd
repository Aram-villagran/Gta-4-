extends Node3D
## Globos de diálogo de la calle: escucha los sucesos del juego, elige a quien
## está más cerca y muestra la frase de npc_bark_solver.gd sobre su cabeza.
## Etiquetas fijas que se reutilizan. _process solo corre mientras hay un globo.

const CityConfig := preload("res://scripts/world/city_config.gd")
const NpcTalk := preload("res://scripts/pedestrian/npc_talk.gd")
const Solver := preload("res://scripts/pedestrian/npc_bark_solver.gd")
const Figurant := preload("res://scripts/pedestrian/npc_figurant.gd")
const Event := Solver.Event

const BUBBLES := 2
const SHOW_MS := 3500
## Descanso entre dos globos cualesquiera y entre dos frases del mismo vecino.
const GLOBAL_MS := 2500
const NPC_MS := 15000
const SPOKE := &"bark_ms"
## Alcance (m) al que se lee un globo y separación entre dos simultáneos.
const REACH := 18.0
const APART := 4.0
const HEAD := Vector3(0.0, 1.3, 0.0)
## Saludo: más lejos que «E — Hablar» (2,2 m), para no hablar encima del aviso.
const GREET_MIN := 2.8
const GREET_MAX := 7.0
## Coche rápido (m/s) y segundos de ventaja: habla el que está delante.
const FAST := 16.0
const LEAD := 0.9

var last_event := -1
var last_line := ""
var _labels: Array[Label3D] = []
var _speakers: Array[Node3D] = [null, null]
var _until: Array[int] = [0, 0]
var _ready_at := 0
var _turn := 0
var _level := 0
var _inside := false
var _weather: Node = null


func _ready() -> void:
	for i in BUBBLES:
		_labels.append(_build_label())
	set_process(false)
	GlobalSignals.vehicle_crash.connect(func(_car, _delta_v): say(Event.CRASH))
	GlobalSignals.wanted_level_changed.connect(_on_wanted_level)
	GlobalSignals.enter_interior.connect(func(_name): _set_inside(true))
	GlobalSignals.exit_interior.connect(_set_inside.bind(false))
	GlobalSignals.player_respawned.connect(_set_inside.bind(false))
	DayNight.phase_changed.connect(func(night: bool): if night: say(Event.NIGHT))
	_weather = get_tree().get_first_node_in_group(&"weather_system")
	var rain := _weather.find_child("RainMultiMesh", true, false) as Node3D if _weather else null
	if rain != null:
		rain.visibility_changed.connect(func(): if _weather.is_storming(): say(Event.RAIN))


## Vigilancia por Timer de lo que no tiene señal propia: el coche del jugador
## que pasa rápido y el jugador a pie que se acerca a un figurante tranquilo.
func watch(player: Node3D, figurants: Array) -> void:
	var car := _car_of(player)
	if car != null:
		if car.linear_velocity.length() > FAST:
			say(Event.FAST_CAR)
		return
	for npc: Node3D in figurants:
		var gap := npc.global_position.distance_to(player.global_position)
		if npc.posed and gap > GREET_MIN and gap < GREET_MAX and _can_speak(npc):
			_speak(npc, _small_talk())
			return


## Un suceso: responde el vecino libre más cercano. Falso si nadie habla.
func say(event: int) -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or not _allowed():
		return false
	var car := _car_of(player)
	var ear := player.global_position if car == null \
		else car.global_position + car.linear_velocity * LEAD
	var best: Node3D = null
	var best_gap := REACH
	for npc: Node3D in get_tree().get_nodes_in_group(Figurant.GROUP) \
			+ AiScheduler.query_nodes(ear, REACH, &"pedestrians"):
		var gap := npc.global_position.distance_to(ear)
		if gap < best_gap and _can_speak(npc):
			best = npc
			best_gap = gap
	return best != null and _speak(best, event)


## Frase que se ve ahora, o "" (pruebas).
func shown_line() -> String:
	for label in _labels:
		if label.visible:
			return label.text
	return ""


func hush() -> void:
	for label in _labels:
		label.visible = false
	set_process(false)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var busy := false
	for i in BUBBLES:
		if not _labels[i].visible:
			continue
		if GlobalSignals.is_player_dead or now >= _until[i] \
				or not is_instance_valid(_speakers[i]) or not _present(_speakers[i]):
			_labels[i].visible = false
			continue
		_labels[i].global_position = _speakers[i].global_position + HEAD
		busy = true
	set_process(busy)


func _allowed() -> bool:
	return not GlobalSignals.is_player_dead and not _inside \
		and Time.get_ticks_msec() >= _ready_at


## En pie, a la vista del mundo y sin estar ya en otra conversación.
func _can_speak(npc: Node3D) -> bool:
	if not _allowed() or not _present(npc) or NpcTalk.is_talking(npc):
		return false
	if Time.get_ticks_msec() < int(npc.get_meta(SPOKE, 0)):
		return false
	for i in BUBBLES:
		if _labels[i].visible and _labels[i].global_position.distance_to(npc.global_position) < APART:
			return false
	return true


func _present(npc: Node3D) -> bool:
	if not npc.is_visible_in_tree() or not npc.has_method(&"get_state"):
		return false
	var state: String = npc.call(&"get_state")
	return state == "walk" or state == "flee"


func _speak(npc: Node3D, event: int) -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var now := Time.get_ticks_msec()
	var slot := 0 if not _labels[0].visible else 1
	last_event = event
	last_line = Solver.pick(CityConfig.neighborhood_at(npc.global_position),
		Solver.ride_of(_car_of(player)), event, _turn, last_line)
	_turn += 1
	_ready_at = now + GLOBAL_MS
	npc.set_meta(SPOKE, now + NPC_MS)
	_speakers[slot] = npc
	_until[slot] = now + SHOW_MS
	_labels[slot].text = last_line
	_labels[slot].global_position = npc.global_position + HEAD
	_labels[slot].visible = true
	set_process(true)
	return true


## De qué se platica al pasar: la lluvia manda sobre la noche y esta, sobre el saludo.
func _small_talk() -> int:
	if _weather != null and _weather.is_storming():
		return Event.RAIN
	return Event.NIGHT if DayNight.night else Event.GREETING


## Coche que conduce el jugador, o null si va a pie.
func _car_of(player: Node3D) -> RigidBody3D:
	if player.get(&"active") == true:
		return null
	return get_tree().get_first_node_in_group(&"player_vehicle") as RigidBody3D


func _on_wanted_level(level: int) -> void:
	if level > _level:
		say(Event.CHASE)
	_level = level


func _set_inside(inside: bool) -> void:
	_inside = inside
	if inside:
		hush()


func _build_label() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.pixel_size = 0.007
	label.modulate = Color(0.08, 0.08, 0.1)
	label.outline_modulate = Color(0.97, 0.96, 0.92)
	label.outline_size = 18
	label.width = 460.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.visible = false
	add_child(label)
	return label
