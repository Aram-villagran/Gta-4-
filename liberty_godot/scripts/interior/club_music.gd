extends Node
## Ritmo procedural del club: bombo de cuatro tiempos y charles a corcheas
## sintetizados en tiempo real con AudioStreamGenerator. No usa assets externos.

const SAMPLE_RATE := 22050.0
const BPM := 120.0
const KICK_DECAY := 18.0
const HAT_DECAY := 90.0
const KICK_GAIN := 0.55
const HAT_GAIN := 0.10

var active := false

var _audio_player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null
var _samples_per_beat := 0.0
var _clock := 0.0
var _kick_phase := 0.0
var _noise_state := 0.0


func _ready() -> void:
	# En headless no se crea playback: nadie lo escucha y se fugaba al salir.
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_samples_per_beat = SAMPLE_RATE * 60.0 / BPM
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = SAMPLE_RATE
	generator.buffer_length = 0.2
	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "Rhythm"
	_audio_player.stream = generator
	_audio_player.volume_db = -14.0
	add_child(_audio_player)
	_audio_player.play()
	_playback = _audio_player.get_stream_playback()


func set_active(value: bool) -> void:
	active = value
	if _audio_player != null:
		_audio_player.stream_paused = not value


## Suelta el playback sintetizado al salir del árbol: si el nodo muere con
## la radio sonando, el AudioServer conserva la referencia hasta cerrar.
func _exit_tree() -> void:
	if _audio_player != null:
		_audio_player.stop()
		_audio_player.stream = null
	_playback = null

func _process(_delta: float) -> void:
	if not active or _playback == null:
		return
	var frames := _playback.get_frames_available()
	for i in frames:
		var beat_position := fmod(_clock, _samples_per_beat) / SAMPLE_RATE
		var eighth_position := fmod(_clock, _samples_per_beat * 0.5) / SAMPLE_RATE
		var sample := _kick(beat_position) + _hat(eighth_position)
		_playback.push_frame(Vector2(sample, sample))
		_clock += 1.0


func _kick(time_since_beat: float) -> float:
	# Seno de 62 Hz con envolvente exponencial: golpe de bombo.
	_kick_phase += TAU * 62.0 / SAMPLE_RATE
	if _kick_phase > TAU:
		_kick_phase -= TAU
	if time_since_beat > 0.35:
		return 0.0
	return sin(_kick_phase) * exp(-time_since_beat * KICK_DECAY) * KICK_GAIN


func _hat(time_since_beat: float) -> float:
	# Ruido filtrado muy corto en cada corchea.
	_noise_state = lerpf(_noise_state, randf_range(-1.0, 1.0), 0.5)
	if time_since_beat > 0.06:
		return 0.0
	return _noise_state * exp(-time_since_beat * HAT_DECAY) * HAT_GAIN
