extends RefCounted
## Síntesis procedural de efectos de sonido. Genera AudioStreamWAV de 16 bits
## mono a 22050 Hz sin usar ningún asset externo.

const RATE := 22050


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
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


## Disparo: chasquido de ruido + cuerpo grave. Diferenciado por arma.
static func gunshot(kind: String) -> AudioStreamWAV:
	var duration := 0.30
	var body_hz := 95.0
	var decay := 16.0
	var noise_gain := 0.75
	match kind:
		"rifle":
			duration = 0.20
			body_hz = 140.0
			decay = 24.0
			noise_gain = 0.9
		"rocket":
			duration = 0.75
			body_hz = 55.0
			decay = 5.0
			noise_gain = 0.5
	var count := int(RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var env := exp(-t * decay)
		var crack := exp(-t * 120.0) * 0.7
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.5)
		phase += TAU * body_hz / RATE
		var tone := sin(phase) * 0.9
		samples[i] = (noise * noise_gain + tone) * env + noise * crack
	return _wav(samples)


## Explosión: estruendo grave con cola de ruido.
static func explosion() -> AudioStreamWAV:
	var count := int(RATE * 1.4)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise := 0.0
	var rumble_phase := 0.0
	for i in count:
		var t := float(i) / RATE
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.35)
		rumble_phase += TAU * 42.0 / RATE
		var env := exp(-t * 2.6)
		var crack := exp(-t * 30.0) * 0.6
		samples[i] = (noise * 0.85 + sin(rumble_phase) * 0.7) * env + noise * crack
	return _wav(samples)


## Motor: zumbido armónico de 0,5 s en bucle (60 Hz y armónicos enteros).
static func engine_loop() -> AudioStreamWAV:
	var duration := 0.5
	var count := int(RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var noise := 0.0
	for i in count:
		var t := float(i) / RATE
		var base := TAU * 60.0 * t
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.08)
		var flutter := 0.9 + 0.1 * sin(TAU * 2.0 * t)
		samples[i] = (sin(base) * 0.5 + sin(base * 2.0) * 0.24
			+ sin(base * 3.0) * 0.12 + noise * 0.1) * flutter * 0.7
	return _wav(samples, true)


## Chirrido de neumáticos: ruido agudo modulado, 0,4 s en bucle.
static func screech_loop() -> AudioStreamWAV:
	var count := int(RATE * 0.4)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.85
		previous = raw
		var wobble := 0.75 + 0.25 * sin(TAU * 11.0 * t)
		samples[i] = filtered * wobble * 0.35
	return _wav(samples, true)


## Sirena de dos tonos alternos, 2 s en bucle.
static func siren_loop() -> AudioStreamWAV:
	var count := int(RATE * 2.0)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var segment := int(RATE * 0.5)
	var phase := 0.0
	for i in count:
		var freq := 700.0 if (i / segment) % 2 == 0 else 950.0
		phase = TAU * freq * (float(i % segment) / RATE)
		var edge := minf(float(i % segment) / 600.0, 1.0)
		samples[i] = sin(phase) * 0.45 * edge
	return _wav(samples, true)


## Golpe mecánico del acople: ruido seco y un cuerpo grave muy corto.
static func thump() -> AudioStreamWAV:
	var count := int(RATE * 0.12)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.6
		previous = raw
		phase += TAU * 150.0 / RATE
		var env := exp(-t * 34.0)
		samples[i] = (filtered * 0.55 + sin(phase) * 0.8) * env
	return _wav(samples)


## Frenada fuerte: roce grave con un silbido de pastillas, 0,3 s en bucle.
static func brake_loop() -> AudioStreamWAV:
	var count := int(RATE * 0.3)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.92
		previous = raw
		var squeal := sin(TAU * 1250.0 * t) * 0.18
		var rumble := sin(TAU * 70.0 * t) * 0.25
		samples[i] = (filtered * 0.3 + squeal + rumble) * 0.6
	return _wav(samples, true)


## Marcador de impacto: clic seco de dos armónicos muy agudos y cortos.
static func hitmarker() -> AudioStreamWAV:
	var count := int(RATE * 0.07)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / RATE
		var env := exp(-t * 55.0)
		samples[i] = (sin(TAU * 1800.0 * t) * 0.55
			+ sin(TAU * 2600.0 * t) * 0.3) * env
	return _wav(samples)


## Siseo del barril a punto de estallar: ruido agudo filtrado, 0,30 s.
static func hiss() -> AudioStreamWAV:
	var count := int(RATE * 0.30)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.92
		previous = raw
		var env := minf(t * 20.0, 1.0) * exp(-t * 5.0)
		# Fundido de salida en los últimos 40 ms para evitar el clic final.
		var fade := clampf((0.30 - t) / 0.04, 0.0, 1.0)
		samples[i] = filtered * env * fade * 0.4
	return _wav(samples)


## Moneda: dos notas ascendentes cortas.
static func money() -> AudioStreamWAV:
	var count := int(RATE * 0.3)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var split := int(RATE * 0.13)
	for i in count:
		var t := float(i) / RATE
		var local := t if i < split else t - float(split) / RATE
		var freq := 880.0 if i < split else 1320.0
		var env := exp(-local * 14.0)
		samples[i] = sin(TAU * freq * local) * env * 0.5
	return _wav(samples)


## Golpe de suela reutilizable: cuerpo grave más roce de ruido filtrado.
static func _thud(body_hz: float, decay: float, grit_gain: float,
		duration: float, gain: float) -> AudioStreamWAV:
	var count := int(RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var grit := raw - previous * 0.8
		previous = raw
		phase += TAU * body_hz / RATE
		var env := exp(-t * decay)
		var fade := clampf((duration - t) / 0.02, 0.0, 1.0)
		samples[i] = (sin(phase) * 0.7 + grit * grit_gain) * env * fade * gain
	return _wav(samples)


## Paso a pie: más seco al correr y más sordo agachado.
static func footstep(kind: String) -> AudioStreamWAV:
	match kind:
		"run":
			return _thud(150.0, 26.0, 0.45, 0.14, 0.7)
		"crouch":
			return _thud(85.0, 34.0, 0.3, 0.20, 0.35)
	return _thud(120.0, 30.0, 0.45, 0.16, 0.55)


## Aterrizaje: el golpe de suela, más grave y con cola.
static func landing() -> AudioStreamWAV:
	return _thud(62.0, 12.0, 0.5, 0.34, 0.62)


## Daño recibido: chasquido seco y corto.
static func hurt() -> AudioStreamWAV:
	return _thud(110.0, 30.0, 0.65, 0.18, 0.55)


## Salto: soplo de aire y ropa con un tono corto que sube.
static func jump() -> AudioStreamWAV:
	var duration := 0.26
	var count := int(RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.75
		previous = raw
		phase += TAU * (420.0 + 900.0 * t) / RATE
		var env := minf(t * 18.0, 1.0) * exp(-t * 6.5)
		# Fundido de salida: sin él la última muestra corta en seco (clic).
		var fade := clampf((duration - t) / 0.02, 0.0, 1.0)
		samples[i] = (filtered * 0.3 + sin(phase) * 0.25) * env * fade * 0.6
	return _wav(samples)


## Recarga: tres golpes mecánicos (soltar, meter y cerrar el cargador).
static func reload_clicks() -> AudioStreamWAV:
	var duration := 0.42
	var clicks := [0.0, 0.18, 0.33]
	var count := int(RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var previous := 0.0
	for i in count:
		var t := float(i) / RATE
		var raw := randf_range(-1.0, 1.0)
		var filtered := raw - previous * 0.55
		previous = raw
		var value := 0.0
		for start in clicks:
			var age: float = t - start
			if age < 0.0:
				continue
			var env := exp(-age * 45.0)
			value += (filtered * 0.5 + sin(TAU * 240.0 * age) * 0.4) * env
		samples[i] = value * 0.55
	return _wav(samples)
