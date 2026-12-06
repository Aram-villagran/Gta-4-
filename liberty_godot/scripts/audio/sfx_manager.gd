extends Node
## Autoload de audio procedural: disparos, explosiones, monedas, motor con
## pitch por RPM, chirrido de ruedas y sirenas policiales.
## Autoload: Project Settings → Autoload → SfxManager

const Synth := preload("res://scripts/audio/sfx_synth.gd")
const POOL_SIZE := 10

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _index := 0
var _engine: AudioStreamPlayer3D = null
var _screech: AudioStreamPlayer3D = null
var _siren: AudioStreamPlayer3D = null
var _brake: AudioStreamPlayer3D = null
var _ui: AudioStreamPlayer = null


func _ready() -> void:
	_streams = {
		"pistol": Synth.gunshot("pistol"),
		"rifle": Synth.gunshot("rifle"),
		"rocket": Synth.gunshot("rocket"),
		"explosion": Synth.explosion(),
		"money": Synth.money(),
		"shift": Synth.thump(),
		"hit": Synth.hitmarker(),
		"hiss": Synth.hiss(),
	}
	# Sin tarjeta de sonido (headless) no se crean reproductores: los buffers
	# quedarían vivos en el ObjectDB al cerrar y las pruebas no oyen nada igual.
	if AudioServer.get_driver_name() == "Dummy":
		return
	_build_pool()
	_engine = _make_loop_player(Synth.engine_loop(), -14.0)
	_screech = _make_loop_player(Synth.screech_loop(), -60.0)
	_siren = _make_loop_player(Synth.siren_loop(), -8.0)
	_siren.max_distance = 160.0
	_siren.unit_size = 18.0
	_brake = _make_loop_player(Synth.brake_loop(), -60.0)
	_ui = AudioStreamPlayer.new()
	_ui.volume_db = -4.0
	add_child(_ui)


func _process(_delta: float) -> void:
	if _siren == null:
		return
	var patrol := get_tree().get_first_node_in_group("police")
	if patrol == null:
		if _siren.playing:
			_siren.stop()
		return
	_siren.global_position = patrol.global_position
	if not _siren.playing:
		_siren.play()


## Suelta los reproductores y sus streams al cerrar para no dejar
## AudioStreamWAV/playback vivos en el ObjectDB.
func _exit_tree() -> void:
	for player in [_engine, _screech, _siren, _brake, _ui]:
		if player != null:
			player.stop()
			player.stream = null
	for player in _pool:
		player.stop()
		player.stream = null
	_streams.clear()


func _build_pool() -> void:
	for i in POOL_SIZE:
		var player := AudioStreamPlayer3D.new()
		player.name = "Sfx%d" % i
		player.unit_size = 12.0
		player.max_distance = 150.0
		player.attenuation_filter_cutoff_hz = 9000.0
		add_child(player)
		_pool.append(player)


func _make_loop_player(stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.unit_size = 14.0
	player.max_distance = 150.0
	add_child(player)
	return player


func _play(stream_name: String, position3: Vector3, volume_db: float = 0.0,
		pitch: float = 1.0) -> void:
	if not _streams.has(stream_name) or _pool.is_empty():
		return
	var player := _pool[_index]
	_index = (_index + 1) % _pool.size()
	player.stream = _streams[stream_name]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.global_position = position3
	player.play()


func play_gunshot(weapon_type: int, position3: Vector3) -> void:
	var names: Array[String] = ["pistol", "rifle", "rocket"]
	var name: String = names[clampi(weapon_type, 0, 2)]
	_play(name, position3, -4.0 if name != "rocket" else 0.0)


func play_explosion(position3: Vector3) -> void:
	_play("explosion", position3, 2.0)


## Siseo corto del explosivo que arma su aviso antes de detonar.
func play_hiss(position3: Vector3) -> void:
	_play("hiss", position3, -6.0, randf_range(0.9, 1.1))


func play_money(position3: Vector3) -> void:
	_play("money", position3, -3.0, randf_range(0.95, 1.08))


## Clic corto del marcador de impacto; suena en la cabeza, no en el mundo.
func play_hitmarker() -> void:
	if _ui == null:
		return
	_ui.stream = _streams["hit"]
	_ui.play()


## Golpe mecánico al acoplar la marcha siguiente.
func play_gear_shift(position3: Vector3) -> void:
	_play("shift", position3, -6.0, randf_range(0.92, 1.05))


## Motor del vehículo del jugador. `active` apaga el bucle al bajar del coche.
func update_engine(position3: Vector3, rpm: float, active: bool) -> void:
	if _engine == null:
		return
	if not active:
		if _engine.playing:
			_engine.stop()
		return
	_engine.global_position = position3
	_engine.pitch_scale = clampf(rpm / 2600.0, 0.55, 2.4)
	_engine.volume_db = lerpf(-18.0, -6.0, clampf(rpm / 6500.0, 0.0, 1.0))
	if not _engine.playing:
		_engine.play()


## Chirrido de neumáticos con intensidad 0..1.
func update_screech(position3: Vector3, intensity: float) -> void:
	if _screech == null:
		return
	if intensity <= 0.01:
		if _screech.playing:
			_screech.stop()
		return
	_screech.global_position = position3
	_screech.pitch_scale = 0.85 + intensity * 0.4
	_screech.volume_db = lerpf(-30.0, -8.0, clampf(intensity, 0.0, 1.0))
	if not _screech.playing:
		_screech.play()


## Frenada fuerte (>40 km/h) con intensidad 0..1.
func update_brake(position3: Vector3, intensity: float) -> void:
	if _brake == null:
		return
	if intensity <= 0.01:
		if _brake.playing:
			_brake.stop()
		return
	_brake.global_position = position3
	_brake.pitch_scale = 0.9 + intensity * 0.35
	_brake.volume_db = lerpf(-26.0, -7.0, clampf(intensity, 0.0, 1.0))
	if not _brake.playing:
		_brake.play()
