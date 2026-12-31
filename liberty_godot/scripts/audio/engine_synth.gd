extends RefCounted
## Síntesis procedural del motor multicapa: ronroneo grave de escape, armónicos
## por cilindros, silbido de admisión/turbo, descarga al subir de marcha y
## chirrido de neumáticos. Son AudioStreamWAV de 16 bits compartidos.

const RATE := 22050

## Buffers compartidos: se sintetizan en el primer vehículo que tenga audio.
static var _cache: Dictionary = {}


## Sin pantalla ni tarjeta de sonido no hay nada que reproducir.
static func is_audio_available() -> bool:
	return DisplayServer.get_name() != "headless" \
		and AudioServer.get_driver_name() != "Dummy"


## Crea el nodo de audio del vehículo. Sin audio devuelve null y no reserva nada.
static func create(parent: Node3D) -> Node3D:
	if not is_audio_available():
		return null
	var synth := EngineSynthNode.new()
	synth.name = "EngineSynth"
	synth.build(streams())
	if parent != null:
		parent.add_child(synth)
	return synth


## Las seis capas del motor, generadas una sola vez para todos los vehículos.
static func streams() -> Dictionary:
	if _cache.is_empty():
		_cache = {
			"exhaust": _exhaust_loop(),
			"harmonics": _harmonics_loop(),
			"turbo": _turbo_loop(),
			"blowoff": _blowoff(),
			"squeal_soft": _squeal_loop(900.0, 7.5),
			"squeal_hard": _squeal_loop(1450.0, 12.5),
		}
	return _cache


## Empaqueta muestras en un AudioStreamWAV (mono, 16 bits, poco endian).
static func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var value := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = value & 0xFF
		bytes[i * 2 + 1] = (value >> 8) & 0xFF
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


## Escape: ronroneo grave de 40 Hz, 0,6 s en bucle de ciclos enteros.
static func _exhaust_loop() -> AudioStreamWAV:
	var count := int(RATE * 0.6)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise := 0.0
	for i in count:
		var t := float(i) / RATE
		var base := TAU * 40.0 * t
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.1)
		var growl := sin(base) * 0.55 + sin(base * 2.0) * 0.28
		growl += sin(base * 3.0) * 0.14 + sin(base * 5.0) * 0.06
		var pulse := 0.85 + 0.15 * sin(TAU * 10.0 * t)
		samples[i] = (growl * pulse + noise * 0.18) * 0.8
	return _wav(samples, true)


## Armónicos por cilindros: zumbido de admisión, 0,4 s en bucle de ciclos enteros.
static func _harmonics_loop() -> AudioStreamWAV:
	var count := int(RATE * 0.4)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise := 0.0
	for i in count:
		var t := float(i) / RATE
		var base := TAU * 120.0 * t
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.12)
		var hum := sin(base) * 0.42 + sin(base * 2.0) * 0.2
		hum += sin(base * 3.0) * 0.11 + sin(base * 4.0) * 0.06
		var grit := sin(TAU * 2400.0 * t) * 0.03
		samples[i] = (hum + grit + noise * 0.12) * 0.7
	return _wav(samples, true)


## Admisión y turbo: silbido agudo de 1650 Hz con aire filtrado, 0,3 s.
static func _turbo_loop() -> AudioStreamWAV:
	var count := int(RATE * 0.3)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var air := raw - previous * 0.9
		previous = raw
		var whistle := sin(TAU * 1650.0 * t) * 0.34
		whistle += sin(TAU * 2500.0 * t) * 0.14
		var wobble := 0.9 + 0.1 * sin(TAU * 20.0 * t)
		samples[i] = (whistle + air * 0.25) * wobble * 0.55
	return _wav(samples, true)


## Descarga al subir de marcha: 120 ms de aire con el tono cayendo, one-shot.
static func _blowoff() -> AudioStreamWAV:
	var count := int(RATE * 0.12)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.72
		previous = raw
		phase += TAU * lerpf(2400.0, 1100.0, t / 0.12) / RATE
		var env := minf(t * 90.0, 1.0) * exp(-t * 22.0)
		var fade := clampf((0.12 - t) / 0.02, 0.0, 1.0)
		samples[i] = (filtered * 0.5 + sin(phase) * 0.3) * env * fade
	return _wav(samples)


## Chirrido de neumático: ruido agudo más un tono de intensidad, 0,4 s en bucle.
static func _squeal_loop(tone_hz: float, sway_hz: float) -> AudioStreamWAV:
	var count := int(RATE * 0.4)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.88
		previous = raw
		var wobble := 0.72 + 0.28 * sin(TAU * sway_hz * t)
		var tone := sin(TAU * tone_hz * t) * 0.22
		samples[i] = (filtered * 0.42 + tone) * wobble * 0.55
	return _wav(samples, true)


## Reproductor multicapa: `update` guarda las lecturas físicas y
## `_physics_process` las convierte en volumen y tono con suavizado exponencial.
class EngineSynthNode extends Node3D:
	const KEYS: Array[String] = [
		"Exhaust", "Harmonics", "Turbo", "Blowoff", "SquealSoft", "SquealHard",
	]
	const STREAM_KEYS: Array[String] = [
		"exhaust", "harmonics", "turbo", "blowoff", "squeal_soft", "squeal_hard",
	]
	## Velocidad de suavizado (1/s) de cada capa; el escape sigue al gas con
	## calma y los chirridos responden casi al instante.
	const RATES: Array[float] = [14.0, 18.0, 11.0, 20.0, 22.0, 20.0]
	const BLOWOFF := 3
	const SILENT_DB := -60.0
	const BLOWOFF_DB := -6.0
	## El turbo solo sopla por encima de 4800 RPM y tarda 1700 más en llenarse.
	const TURBO_RPM := 4800.0
	const TURBO_SPAN := 1700.0
	## Deslizamiento lateral (m/s) del chirrido suave y del intenso.
	const SOFT_SLIP := 2.0
	const HARD_SLIP := 4.0
	const UNIT_SIZE := 10.0
	const MAX_DISTANCE := 90.0

	var _players: Array[AudioStreamPlayer3D] = []
	var _target_db := PackedFloat32Array()
	var _target_pitch := PackedFloat32Array()
	## Cada cuántos ticks trabaja. Lo fija quien le pasa las lecturas.
	var every := 1
	var _active := false
	var _rpm := 0.0
	var _throttle := 0.0
	var _speed := 0.0
	var _slip := 0.0
	var _handbrake := false


	func build(streams: Dictionary) -> void:
		_target_db.resize(KEYS.size())
		_target_pitch.resize(KEYS.size())
		for i in KEYS.size():
			var player := AudioStreamPlayer3D.new()
			player.name = KEYS[i]
			player.stream = streams.get(STREAM_KEYS[i])
			player.volume_db = SILENT_DB
			player.unit_size = UNIT_SIZE
			player.max_distance = MAX_DISTANCE
			player.attenuation_filter_cutoff_hz = 9000.0
			add_child(player)
			_players.append(player)
		# La descarga es un golpe seco: su volumen no pasa por el suavizado.
		_players[BLOWOFF].volume_db = BLOWOFF_DB
		set_physics_process(true)


	func _physics_process(delta: float) -> void:
		if _players.is_empty() or (Engine.get_physics_frames() + get_instance_id()) % every != 0:
			return
		delta *= every
		_compute_targets()
		for i in _players.size():
			if i == BLOWOFF:
				continue
			var player := _players[i]
			var weight := 1.0 - exp(-RATES[i] * delta)
			player.volume_db = lerpf(player.volume_db, _target_db[i], weight)
			player.pitch_scale = lerpf(player.pitch_scale, _target_pitch[i], weight)
			_sync_playback(player, i)


	## Convierte las lecturas en objetivos por capa; lo que no toca va a silencio.
	func _compute_targets() -> void:
		var revs := clampf((_rpm - 800.0) / 5800.0, 0.0, 1.0)
		var load := clampf(_throttle, 0.0, 1.0)
		_target_db[0] = _level(lerpf(-15.0, -5.0, 0.45 * load + 0.55 * revs))
		_target_pitch[0] = clampf(_rpm / 2600.0, 0.7, 2.6)
		_target_db[1] = _level(lerpf(-26.0, -10.0, revs * (0.55 + 0.45 * load)))
		_target_pitch[1] = clampf(_rpm / 1800.0, 0.8, 3.6)
		var boost := clampf((_rpm - TURBO_RPM) / TURBO_SPAN, 0.0, 1.0)
		_target_db[2] = _level(lerpf(-26.0, -10.0, boost), boost > 0.0)
		_target_pitch[2] = 0.9 + 0.8 * boost
		var soft := clampf((_slip - SOFT_SLIP) / 0.7, 0.0, 1.0) \
			* (1.0 - clampf((_slip - HARD_SLIP) / 1.2, 0.0, 1.0))
		var hard := clampf((_slip - HARD_SLIP) / 1.2, 0.0, 1.0)
		if _handbrake:
			hard = maxf(hard, 0.85)
		# Parado no hay chirrido: el neumático necesita rodar para cantar.
		var rolling := clampf(_speed / 3.0, 0.0, 1.0)
		soft *= rolling
		hard *= rolling
		_target_db[4] = _level(lerpf(-30.0, -14.0, soft), soft > 0.02)
		_target_pitch[4] = 0.85 + 0.3 * soft
		_target_db[5] = _level(lerpf(-22.0, -6.0, hard), hard > 0.02)
		_target_pitch[5] = 0.9 + 0.45 * hard


	## Volumen objetivo: silencio si el motor está apagado o la capa no toca.
	func _level(db: float, audible: bool = true) -> float:
		return db if _active and audible else SILENT_DB


	## Arranca la capa si tiene algo que decir y la para ya en el mínimo.
	func _sync_playback(player: AudioStreamPlayer3D, index: int) -> void:
		if _target_db[index] > SILENT_DB + 0.5:
			if not player.playing:
				player.play()
		elif player.playing and player.volume_db <= SILENT_DB + 1.5:
			player.stop()


	## Enciende o apaga el motor; al apagarlo las capas bajan y se paran solas.
	func set_active(value: bool) -> void:
		_active = value


	## Lecturas físicas: vueltas, gas, velocidad y deslizamiento lateral en m/s.
	func update(rpm: float, throttle: float, speed_ms: float, lat_slip: float,
			handbrake: bool) -> void:
		_rpm = maxf(rpm, 0.0)
		_throttle = clampf(throttle, 0.0, 1.0)
		_speed = absf(speed_ms)
		_slip = absf(lat_slip)
		_handbrake = handbrake


	## Descarga del turbo al subir de marcha. El tono varía un poco para que
	## dos cambios seguidos no suenen idénticos.
	func notify_upshift() -> void:
		if not _active or _players.is_empty():
			return
		var player := _players[BLOWOFF]
		player.pitch_scale = randf_range(0.94, 1.06)
		player.play()


	## Detiene todas las capas y suelta sus streams al salir del árbol.
	func shutdown() -> void:
		_active = false
		set_physics_process(false)
		for player in _players:
			player.stop()
			player.stream = null
		_players.clear()


	func _exit_tree() -> void:
		shutdown()
