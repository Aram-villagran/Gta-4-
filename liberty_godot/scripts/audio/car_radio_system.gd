extends Node3D
## Radio del coche que conduce el jugador: tres emisoras originales sintetizadas y
## los .ogg, .mp3 o .wav que haya en res://music/. Con N o la rueda del ratón se
## cambia de emisora y la última posición es el apagado. Hay una sola radio para
## todos los coches, así que al volver a subir, aunque sea a otro, sigue la misma.
## Las canciones se generan una vez en segundo plano al cargar la ciudad.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const SfxSynth := preload("res://scripts/audio/sfx_synth.gd")
const MUSIC_DIR := "res://music"
const OFF_NAME := "Radio apagada"
const VOLUME_DB := -13.0
## Cada cuánto se comprueba si el jugador sigue al volante (s).
const CHECK_INTERVAL := 0.2
const BARS := 8
const STEPS := 16
const ROOT_HZ := 55.0
## Compases de 16 pasos. Batería: k bombo, s caja, h charles o güiro, "." silencio.
## Bajo y melodía: grado del acorde del compás (1, 3, 5, 8 es la octava). La
## melodía alterna dos compases y los acordes son [semitonos sobre la1, tercera].
const STATIONS: Array[Dictionary] = [
	{"name": "Cumbia Banquetera", "bpm": 92.0, "lead_wave": 0,
		"drums": ["k.......k.......", "....s.......s.s.", "h.hhh.hhh.hhh.hh"],
		"bass": "1.......5...8...", "lead": ["..1.3.5...5.3...", "..5.8.5...3.1.3."],
		"chords": [[0, 3], [0, 3], [5, 3], [5, 3], [7, 4], [7, 4], [0, 3], [7, 4]]},
	{"name": "Crucero Nocturno", "bpm": 112.0, "lead_wave": 1,
		"drums": ["k...k...k...k...", "....s.......s...", "..h...h...h...hh"],
		"bass": "1.1.1.1.1.1.8.5.", "lead": ["1..3..5...8.....", "8..5..3...5....."],
		"chords": [[0, 3], [0, 3], [8, 4], [8, 4], [3, 4], [3, 4], [10, 4], [10, 4]]},
	{"name": "Radio Taller", "bpm": 84.0, "lead_wave": 2,
		"drums": ["k..k......k.....", "....s.......s..s", "h.h.h.h.h.h.hhh."],
		"bass": "1..1......5.8...", "lead": ["....5.3.1.......", "....3.5.8...5..."],
		"chords": [[0, 3], [5, 3], [0, 3], [3, 4], [0, 3], [5, 3], [8, 4], [7, 4]]},
]

## Lo que tardó cada emisora en su hilo de trabajo (ms), para vigilar el coste.
var bake_ms := PackedInt32Array()

var _files: Array[String] = []
var _streams: Array[AudioStream] = []
var _task := -1
var _station := 0
var _player: AudioStreamPlayer = null
var _driver: Node = null
var _boarding: Node = null


func _ready() -> void:
	add_to_group(&"car_radio")
	_scan_music_folder()
	_streams.resize(STATIONS.size() + _files.size())
	bake_ms.resize(_streams.size())
	_task = WorkerThreadPool.add_group_task(_bake, _streams.size(), -1, false, "Radio")
	_player = AudioStreamPlayer.new()
	_player.volume_db = VOLUME_DB
	add_child(_player)
	var timer := Timer.new()
	timer.wait_time = CHECK_INTERVAL
	timer.autostart = true
	timer.ignore_time_scale = true  # al morir hay cámara lenta y tardaría en callarse
	timer.timeout.connect(LightFrame.run.bind(_refresh))
	add_child(timer)


## Suelta el sonido al salir del árbol: si el nodo muere con la radio puesta, el
## AudioServer conserva la referencia hasta cerrar. El hilo escribe en este nodo.
func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	_player.stop()
	_player.stream = null


func _scan_music_folder() -> void:
	var dir := DirAccess.open(MUSIC_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		if file.get_extension().to_lower() in ["ogg", "mp3", "wav"]:
			_files.append(MUSIC_DIR + "/" + file)
	_files.sort()


func station_count() -> int:
	return _streams.size() + 1


func current_name() -> String:
	if _station < STATIONS.size():
		return STATIONS[_station]["name"]
	if _station < _streams.size():
		return _files[_station - STATIONS.size()].get_file().get_basename()
	return OFF_NAME


func is_ready() -> bool:
	return _task == -1


func is_sounding() -> bool:
	return _player.playing


## Cambia de emisora y lo anuncia con el aviso de siempre.
func cycle(direction: int) -> void:
	_station = posmod(_station + signi(direction), station_count())
	_player.stop()
	_refresh()
	get_node(^"../..").call(&"_notify", "Radio: %s" % current_name() \
		if _station < _streams.size() else OFF_NAME)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or GlobalSignals.is_ui_blocking() or not _on_air():
		return
	var direction := 0
	if event is InputEventKey and event.physical_keycode == KEY_N:
		direction = 1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		direction = 1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		direction = -1
	if direction != 0:
		cycle(direction)
		get_viewport().set_input_as_handled()


## Solo con el jugador vivo y ya sentado al volante. Bajar, explotar, hundirse, salir
## despedido, morir o reaparecer en otro sitio pasan todos por aquí.
func _on_air() -> bool:
	if not is_instance_valid(_driver):
		_driver = get_tree().get_first_node_in_group(&"player")
		_boarding = _driver.get_node_or_null(^"VehicleBoarding") if _driver != null else null
	return _boarding != null and not GlobalSignals.is_player_dead \
		and not _driver.get(&"active") and _boarding.call(&"driving")


func _refresh() -> void:
	if _task != -1 and WorkerThreadPool.is_group_task_completed(_task):
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	var sound := _task == -1 and _station < _streams.size() and _on_air()
	if sound == _player.playing:
		return
	_player.stop()
	var stream := _streams[_station] if sound else null
	if stream == null:
		return
	_player.stream = stream
	# La emisora sigue emitiendo aunque nadie la oiga: se engancha por donde va.
	_player.play(fmod(Time.get_ticks_msec() / 1000.0, maxf(stream.get_length(), 0.1)))


## En un hilo del grupo: cada tarea escribe solo su casilla de los dos arreglos.
func _bake(index: int) -> void:
	var start := Time.get_ticks_msec()
	if index < STATIONS.size():
		_streams[index] = compose(STATIONS[index])
	else:
		_streams[index] = load(_files[index - STATIONS.size()]) as AudioStream
	bake_ms[index] = Time.get_ticks_msec() - start


## Bucle completo de una emisora. Lo que resuena al final de la canción cae sobre
## su principio, así que el empalme no se nota.
static func compose(station: Dictionary) -> AudioStreamWAV:
	var step := int(SfxSynth.RATE * 15.0 / float(station["bpm"]))
	var mix := PackedFloat32Array()
	mix.resize(step * STEPS * BARS)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for i in STEPS * BARS:
		var bar := i / STEPS
		var chord: Array = station["chords"][bar]
		var lead: String = station["lead"][bar % 2]
		for lane: String in station["drums"]:
			_drum(mix, i * step, lane[i % STEPS], noise)
		_note(mix, i * step, step * 3, _pitch(chord, station["bass"][i % STEPS]), 3, 0.30)
		_note(mix, i * step, step * 5, _pitch(chord, lead[i % STEPS]) * 4.0,
			station["lead_wave"], 0.13)
	return SfxSynth._wav(mix, true)


## Frecuencia de un grado del acorde, 0 es silencio.
static func _pitch(chord: Array, degree: String) -> float:
	var semitones := 0
	match degree:
		"1": semitones = 0
		"3": semitones = chord[1]
		"5": semitones = 7
		"8": semitones = 12
		_: return 0.0
	return ROOT_HZ * pow(2.0, (chord[0] + semitones) / 12.0)


static func _drum(mix: PackedFloat32Array, at: int, kind: String,
		noise: RandomNumberGenerator) -> void:
	if kind == ".":
		return
	var length := int(SfxSynth.RATE * {"k": 0.22, "s": 0.16, "h": 0.04}[kind])
	var previous := 0.0
	for i in length:
		var t := float(i) / SfxSynth.RATE
		var hiss := noise.randf_range(-1.0, 1.0)
		var value := 0.0
		match kind:
			"k": value = sin(TAU * (48.0 * t + 3.2 * (1.0 - exp(-t * 28.0)))) * exp(-t * 14.0) * 0.55
			"s": value = (hiss * 0.24 + sin(TAU * 185.0 * t) * 0.16) * exp(-t * 26.0)
			"h": value = (hiss - previous) * exp(-t * 95.0) * 0.07
		previous = hiss
		mix[(at + i) % mix.size()] += value


## Una nota con ataque corto y caída. Ondas: 0 órgano, 1 pulso, 2 punteo, 3 bajo.
static func _note(mix: PackedFloat32Array, at: int, length: int, hz: float,
		wave: int, gain: float) -> void:
	if hz <= 0.0:
		return
	for i in length:
		var t := float(i) / SfxSynth.RATE
		var phase := TAU * hz * t
		var value := 0.0
		match wave:
			0: value = sin(phase) + 0.5 * sin(phase * 2.0) + 0.3 * sin(phase * 3.0)
			1: value = tanh(sin(phase + 0.6 * sin(phase * 0.5)) * 2.5)
			2: value = (sin(phase) + 0.4 * sin(phase * 4.0) * exp(-t * 20.0)) * exp(-t * 5.0) * 1.6
			_: value = sin(phase) + 0.35 * sin(phase * 2.0)
		var fade := minf(t * 180.0, 1.0) * (1.0 - float(i) / length)
		mix[(at + i) % mix.size()] += value * fade * gain
