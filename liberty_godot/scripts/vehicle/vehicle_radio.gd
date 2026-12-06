extends Node
## Radio del vehículo: tres emisoras sintetizadas y cualquier archivo .ogg o
## .mp3 que encuentre en res://music/. La rueda del ratón cambia de emisora
## mientras se conduce; la última posición es el apagado.

const SAMPLE_RATE := 22050.0
const DIR := "res://music"
const KICK_GAIN := 0.5
const HAT_GAIN := 0.08

const STATIONS: Array[Dictionary] = [
	{"name": "Liberty FM", "bpm": 96.0, "bass": 55.0, "lead": 220.0, "wave": 0},
	{"name": "Radio Triangle", "bpm": 122.0, "bass": 65.0, "lead": 330.0, "wave": 1},
	{"name": "East Side Electro", "bpm": 138.0, "bass": 49.0, "lead": 415.0, "wave": 2},
]

var _generator: AudioStreamPlayer = null
var _file_player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null
var _files: Array[String] = []
var _station := 0
var _driving := false
var _clock := 0.0
var _kick_phase := 0.0
var _lead_phase := 0.0
var _noise := 0.0


func _ready() -> void:
	# En headless no se crea playback: nadie lo escucha y se fugaba al salir.
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_scan_music_folder()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = SAMPLE_RATE
	generator.buffer_length = 0.2
	_generator = AudioStreamPlayer.new()
	_generator.name = "Synth"
	_generator.stream = generator
	_generator.volume_db = -17.0
	add_child(_generator)
	_generator.play()
	_playback = _generator.get_stream_playback()
	_file_player = AudioStreamPlayer.new()
	_file_player.name = "Files"
	_file_player.volume_db = -10.0
	add_child(_file_player)
	_apply_station()


func _scan_music_folder() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null:
		return
	for file in dir.get_files():
		var lower := file.to_lower()
		if lower.ends_with(".ogg") or lower.ends_with(".mp3") or lower.ends_with(".wav"):
			_files.append(DIR + "/" + file)
	_files.sort()


func set_driving(value: bool) -> void:
	_driving = value
	_apply_station()


func station_count() -> int:
	return STATIONS.size() + _files.size() + 1


func current_name() -> String:
	if _is_off():
		return "Radio apagada"
	if _station < STATIONS.size():
		return STATIONS[_station]["name"]
	var file: String = _files[_station - STATIONS.size()]
	return file.get_file().get_basename()


func cycle(direction: int) -> String:
	if station_count() <= 1:
		return current_name()
	_station = posmod(_station + (1 if direction > 0 else -1), station_count())
	_apply_station()
	return current_name()


func _is_off() -> bool:
	return _station == STATIONS.size() + _files.size()


func _apply_station() -> void:
	var synth_on := not _is_off() and _station < STATIONS.size()
	var file_on := not _is_off() and _station >= STATIONS.size()
	if _generator != null:
		_generator.stream_paused = not (synth_on and _driving)
	if _file_player != null:
		_file_player.stream_paused = not (file_on and _driving)
		if file_on:
			var stream = load(_files[_station - STATIONS.size()])
			if stream is AudioStream:
				_file_player.stream = stream
				if _driving:
					_file_player.play()


func _unhandled_input(event: InputEvent) -> void:
	if not _driving or not (event is InputEventMouseButton) or not event.pressed:
		return
	var button := (event as InputEventMouseButton).button_index
	if button == MOUSE_BUTTON_WHEEL_UP:
		cycle(1)
		get_viewport().set_input_as_handled()
	elif button == MOUSE_BUTTON_WHEEL_DOWN:
		cycle(-1)
		get_viewport().set_input_as_handled()


## Suelta el playback sintetizado al salir del árbol: si el nodo muere con
## la radio sonando, el AudioServer conserva la referencia hasta cerrar.
func _exit_tree() -> void:
	if _generator != null:
		_generator.stop()
		_generator.stream = null
	_playback = null

func _process(_delta: float) -> void:
	if not _driving or _is_off() or _station >= STATIONS.size() or _playback == null:
		return
	var station: Dictionary = STATIONS[_station]
	var samples_per_beat: float = SAMPLE_RATE * 60.0 / float(station["bpm"])
	var frames := _playback.get_frames_available()
	for i in frames:
		var beat := fmod(_clock, samples_per_beat) / SAMPLE_RATE
		var eighth := fmod(_clock, samples_per_beat * 0.5) / SAMPLE_RATE
		var sample := _kick(beat) + _hat(eighth) \
			+ _lead(beat, station) * 0.10
		_playback.push_frame(Vector2(sample, sample))
		_clock += 1.0


func _kick(time_since_beat: float) -> float:
	_kick_phase += TAU * 58.0 / SAMPLE_RATE
	if _kick_phase > TAU:
		_kick_phase -= TAU
	if time_since_beat > 0.3:
		return 0.0
	return sin(_kick_phase) * exp(-time_since_beat * 16.0) * KICK_GAIN


func _hat(time_since_beat: float) -> float:
	_noise = lerpf(_noise, randf_range(-1.0, 1.0), 0.5)
	if time_since_beat > 0.05:
		return 0.0
	return _noise * exp(-time_since_beat * 120.0) * HAT_GAIN


func _lead(time_since_beat: float, station: Dictionary) -> float:
	var frequency: float = float(station["lead"])
	var wave: int = int(station["wave"])
	_lead_phase += TAU * frequency / SAMPLE_RATE
	if _lead_phase > TAU:
		_lead_phase -= TAU
	var envelope := exp(-time_since_beat * 6.0)
	var value := sin(_lead_phase)
	if wave == 1:
		value = signf(value) * 0.6
	elif wave == 2:
		value = fmod(_lead_phase / TAU * 4.0, 1.0) * 2.0 - 1.0
	return value * envelope
