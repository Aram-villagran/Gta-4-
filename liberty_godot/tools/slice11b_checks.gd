extends Node
## Rebanada 11b (Fase 4C): game feel y audio total. Cámara que mira a los
## lados en coche y retorno al frente; el resto de la subfase se añade aquí.

const EngineSynth := preload("res://scripts/audio/engine_synth.gd")
const PlayerGuard := preload("res://tools/smoke_player_guard.gd")
const LOOK_PIXELS := -420.0

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _player = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player")


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	await _driving_look()
	_footsteps()
	# [103] deja una estrella y la policía dispara durante [104]: [106] no mide daño.
	var guard := PlayerGuard.new()
	await guard.shelter(_tree, _player)
	await _running_legs()
	guard.release()
	_stride_calibration()
	_walk_vs_sprint()
	_traffic_merge()
	_done = true


## [107] La carrocería de tráfico se funde por material sin perder los nodos
## que leen los extras, el repintado y el giro de las ruedas.
func _traffic_merge() -> void:
	print("[107] 4C: carrocería de tráfico fundida por material")
	var factory = load("res://scripts/vehicle/traffic_factory.gd")
	var car: VehicleBody3D = factory.create("sedan")
	car.position = Vector3(760.0, 1.0, 760.0)
	_district.add_child(car)
	car.set_physics_process(false)
	var meshes: Array = car.find_children("*", "MeshInstance3D", true, false)
	# Los extras añaden cuatro piezas móviles; sin fundir serían 77 mallas.
	_check.call(meshes.size() <= 30,
		"el sedán de tráfico se dibuja con %d mallas" % meshes.size())
	var body := car.get_node_or_null("BodyShell") as MeshInstance3D
	_check.call(body != null and body.mesh != null \
		and body.mesh.get_surface_count() >= 8,
		"la carrocería agrupa sus piezas en superficies por material")
	var chassis := car.get_node_or_null("Chassis") as MeshInstance3D
	_check.call(chassis != null and chassis.mesh is BoxMesh,
		"el chasis sigue siendo la caja que miden los extras")
	var wheels := 0
	for wheel_name in ["WheelFrontLeft", "WheelFrontRight", "WheelRearLeft",
			"WheelRearRight"]:
		var wheel := car.get_node_or_null(wheel_name)
		if wheel != null and wheel.get_node_or_null("Tire") is MeshInstance3D:
			wheels += 1
	_check.call(wheels == 4, "cada rueda conserva su neumático")
	car.free()


## [104] En coche el ratón horizontal gira la vista y la devuelve al frente.
func _driving_look() -> void:
	print("[104] 4C: mirada lateral en coche y retorno al frente")
	var camera = _tree.get_first_node_in_group("camera")
	if camera == null:
		_check.call(false, "hay cámara de persecución")
		return
	var previous = camera.get("_target")
	var driving_before := bool(camera.get("_driving"))
	var anchor := StaticBody3D.new()
	_district.add_child(anchor)
	anchor.global_position = Vector3(0.0, 0.5, 60.0)
	camera.set_target(anchor, true)
	await _wait(2)
	var front: float = camera.rotation.y
	camera.look_horizontal(LOOK_PIXELS)
	await _wait(2)
	var turned: float = camera.rotation.y
	_check.call(absf(angle_difference(front, turned)) > 0.4,
		"el ratón horizontal gira la vista en coche (%.2f rad)" \
			% absf(angle_difference(front, turned)))
	await _wait(140)
	var returned: float = camera.rotation.y
	_check.call(absf(angle_difference(front, returned)) < 0.06,
		"al soltar el ratón la vista vuelve al frente (%.2f rad)" \
			% absf(angle_difference(front, returned)))
	await _look_settles(camera, front)
	camera.set_target(previous, driving_before)
	anchor.free()


## La vuelta al frente es gradual: a medias tras 0,13 s y completa después.
func _look_settles(camera: Node3D, front: float) -> void:
	camera.look_horizontal(LOOK_PIXELS)
	await _wait(8)
	var a_medias: float = absf(angle_difference(front, camera.rotation.y))
	_check.call(a_medias > 0.2,
		"la mirada no salta de golpe: sigue de lado tras 0,13 s (%.2f rad)" % a_medias)
	await _wait(140)
	var final: float = absf(angle_difference(front, camera.rotation.y))
	_check.call(final < 0.06,
		"y termina mirando al frente sola (%.2f rad)" % final)


## [105] Pasos, salto, aterrizaje, daño y recarga: nodo propio y zancadas.
func _footsteps() -> void:
	print("[105] 4C: audio del jugador a pie")
	var audio: Node = _player.get_node_or_null("PlayerAudio") if _player != null else null
	_check.call(audio != null, "el jugador monta su nodo de audio")
	if audio == null:
		return
	_check.call(audio.is_physics_processing() == EngineSynth.is_audio_available(),
		"el audio a pie procesa solo si hay tarjeta de sonido")
	_check.call(float(audio.call("_zancada", 9.0)) > float(audio.call("_zancada", 3.0)),
		"correr alarga la zancada respecto a caminar")
	_check.call(String(audio.call("_tipo_paso", 9.0)) == "run" \
		and String(audio.call("_tipo_paso", 3.0)) == "walk",
		"el sonido del paso cambia al correr")
	var gestor: Node = _tree.root.get_node_or_null("SfxManager")
	_check.call(gestor != null, "el gestor de efectos está vivo")
	if gestor == null:
		return
	_foot_streams(gestor)
	_foot_waves()


func _foot_streams(gestor: Node) -> void:
	# Headless no sintetiza los sonidos a pie (no hay tarjeta): los básicos deben
	# estar siempre y los del jugador justo cuando EngineSynth dice que hay audio.
	var claves: Dictionary = gestor.get("_streams")
	var base := 0
	for clave in ["pistol", "rifle", "rocket", "explosion", "money", "shift", "hit", "hiss"]:
		if claves.has(clave):
			base += 1
	var presentes := 0
	for clave in ["step_walk", "step_run", "step_crouch", "jump", "land", "hurt", "reload"]:
		if claves.has(clave):
			presentes += 1
	_check.call(base == 8 and presentes == (7 if EngineSynth.is_audio_available() else 0) \
		and gestor.has_method("play_footstep") and gestor.has_method("play_jump")
		and gestor.has_method("play_land") and gestor.has_method("play_hurt")
		and gestor.has_method("play_reload"),
		"el gestor registra pasos, salto, aterrizaje, daño y recarga")


func _foot_waves() -> void:
	var synth := preload("res://scripts/audio/sfx_synth.gd")
	var walk: AudioStreamWAV = synth.footstep("walk")
	var crouch: AudioStreamWAV = synth.footstep("crouch")
	_check.call(walk != null and walk.data.size() > 4000,
		"el paso de caminar sintetiza %.0f kB" % (walk.data.size() / 1024.0))
	_check.call(crouch.data.size() > 0 and _energia(crouch) < _energia(walk),
		"el paso agachado suena más apagado (%.3f < %.3f)"
			% [_energia(crouch), _energia(walk)])
	var land: AudioStreamWAV = synth.landing()
	var hurt: AudioStreamWAV = synth.hurt()
	var clicks: AudioStreamWAV = synth.reload_clicks()
	_check.call(land != null and hurt != null and clicks != null \
		and _tres_clics(clicks),
		"aterrizaje, daño y recarga tienen su propia onda")


## [106] Corriendo, el IK de pies se retira: la zancada del clip manda.
func _running_legs() -> void:
	print("[106] 4C: piernas al correr sin IK que las arrastre")
	var driver: Node = _player.get_node_or_null("AnimationDriver") if _player != null else null
	var ik: Node = driver.get("_ik") if driver != null else null
	_check.call(ik != null, "el rig real monta el IK de piernas")
	if ik == null:
		return
	var en_suelo: bool = await _esperar_suelo()
	_check.call(en_suelo, "el jugador está en el suelo para probar las piernas")
	if not en_suelo:
		return
	# El driver manda cada fotograma: se pausa para fijar la velocidad a mano.
	driver.set_physics_process(false)
	var previa: Vector3 = _player.velocity
	ik.call("set_grounded", true)
	_player.velocity = Vector3(0.0, previa.y, -0.8)
	driver.call("_physics_process", 0.016)
	await _wait(45)
	var andando := float(ik.call("influjo_pies"))
	_check.call(andando > 0.5, "casi parado el IK de pies sigue apoyando (%.2f)" % andando)
	_player.velocity = Vector3(0.0, previa.y, -9.0)
	driver.call("_physics_process", 0.016)
	await _wait(45)
	var corriendo := float(ik.call("influjo_pies"))
	_check.call(corriendo < 0.05, "corriendo el IK de pies se retira (%.2f)" % corriendo)
	_player.velocity = previa
	driver.set_physics_process(true)
	await _wait(30)
	_check.call(float(ik.call("influjo_pies")) > 0.5,
		"al parar, el IK de pies vuelve a apoyar los tobillos")


## [118] El ciclo del clip se escala con la velocidad real: la planta no patina.
## La tabla mezcla→m/s se mide del propio modelo; `_speed_blend` es su inversa.
func _stride_calibration() -> void:
	print("[118] 4C: calibración de la zancada")
	var rig = load("res://scripts/visual/character_rig_visual.gd").new()
	var blends: Array[float] = []
	for v in [7.0, 8.0, 9.0]:
		var blend: float = rig.call("_speed_blend", v)
		blends.append(blend)
		var natural: float = rig.call("_natural_speed", blend)
		_check.call(absf(v / natural - 1.0) < 0.03,
			"a %.0f m/s el ciclo va casi a 1× (%.3f×)" % [v, v / natural])
	rig.free()
	_check.call(blends[0] > 1.4 and blends[0] < 1.6 and blends[2] > 1.99,
		"la mezcla cubre el rango de carrera (%.2f · %.2f · %.2f)" % blends)
	var walk = null
	if _player != null:
		for node in _player.find_children("*", "AnimationTree", true, false):
			if (node as AnimationTree).tree_root is AnimationNodeBlendSpace1D:
				walk = node
	_check.call(walk != null and ((walk as AnimationTree).tree_root as AnimationNodeBlendSpace1D) \
		.sync_mode == AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE,
		"las tres marchas comparten un solo ciclo")


## [119] Sin Shift el rig fija el Walk exacto; con Shift la tabla reparte
## Jog y Sprint. El reposo vuelve al Idle.
func _walk_vs_sprint() -> void:
	print("[119] 4C: paseo con Walk y carrera solo con Shift")
	var rig = load("res://scripts/visual/character_rig_visual.gd").new()
	rig.set("_speed", 0.0)
	var quieto: float = rig.call("_blend_objetivo")
	rig.set("_speed", 1.84)
	var paseo: float = rig.call("_blend_objetivo")
	rig.set("_sprinting", true)
	rig.set("_speed", 5.77)
	var trote: float = rig.call("_blend_objetivo")
	rig.set("_speed", 9.0)
	var esprint: float = rig.call("_blend_objetivo")
	rig.free()
	_check.call(absf(paseo) < 0.01 and quieto < -0.99,
		"caminar deja el Walk exacto (%.2f) y parado vuelve al Idle (%.2f)"
			% [paseo, quieto])
	_check.call(absf(trote - 1.0) < 0.03 and esprint > 1.99,
		"con Shift la tabla da Jog a %.2f y Sprint a %.2f" % [trote, esprint])


func _esperar_suelo() -> bool:
	for _i in 150:
		if bool(_player.call("is_on_floor")):
			return true
		await _wait(1)
	return false


## Energía media (RMS) de la onda: un golpe más apagado da menos.
func _energia(stream: AudioStreamWAV) -> float:
	if stream == null:
		return 0.0
	var datos := stream.data
	var suma := 0.0
	for i in range(0, datos.size(), 2):
		var muestra := float(datos[i] | (datos[i + 1] << 8))
		if muestra > 32767.0:
			muestra -= 65536.0
		suma += muestra * muestra
	return sqrt(suma / maxf(float(datos.size() / 2), 1.0)) / 32768.0


## Los tres golpes de la recarga dejan tres picos separados en la onda.
func _tres_clics(stream: AudioStreamWAV) -> bool:
	var datos := stream.data
	var picos := 0
	for tramo in [[0.0, 0.08], [0.16, 0.22], [0.31, 0.40]]:
		var desde := int(float(tramo[0]) * 22050.0) * 2
		var hasta := int(float(tramo[1]) * 22050.0) * 2
		var maximo := 0
		for i in range(desde, mini(hasta, datos.size()), 2):
			maximo = maxi(maximo, absi(datos[i] | (datos[i + 1] << 8)))
		if maximo > 4000:
			picos += 1
	return picos == 3


func _wait(frames: int) -> void:
	for _i in frames:
		await _tree.physics_frame
