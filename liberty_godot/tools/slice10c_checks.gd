extends Node
## Rebanada 10c: cierra 3.3 y 3.4 sobre el rig real. IK de manos al volante y
## pies al suelo, inclinación de 5° al correr, balanceo al girar, impulso de
## salto de 0,12 s, aterrizaje de 0,18 s y apuntar agachado sin perder Ctrl.

const TICKS_MAX := 240
const TOLERANCIA := 0.05

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _player: Node3D = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player") as Node3D


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	add_child(preload("res://tools/ped_truce.gd").new())
	await _check_ik()
	_done = _ik() == null
	if _done: return
	await _check_wheel()
	await _check_feet()
	await _check_tilt()
	await _check_jump()
	await _check_aim_crouch()
	_done = true


## [87] El jugador monta dos cadenas TwoBoneIK3D con objetivo y polo.
func _check_ik() -> void:
	print("[87] IK de brazos y piernas con objetivo y polo")
	var ik = _ik()
	_check.call(ik != null, "el jugador monta el IK procedural")
	if ik == null:
		return
	var brazos = ik.call("modificador_brazos")
	var piernas = ik.call("modificador_piernas")
	_check.call(brazos != null and brazos.setting_count == 2, "el IK de brazos tiene dos cadenas")
	_check.call(piernas != null and piernas.setting_count == 2, "el IK de piernas tiene dos cadenas")
	_check.call(String(brazos.get_root_bone_name(0)) == "upperarm_l"
		and String(brazos.get_end_bone_name(1)) == "hand_r",
		"las cadenas usan los huesos del esqueleto (65 huesos)")
	var objetivo: NodePath = brazos.get_target_node(0)
	_check.call(not objetivo.is_empty() and not brazos.get_pole_node(0).is_empty(),
		"cada cadena tiene objetivo y polo (TwoBoneIK3D lo exige)")


## [88] Conduciendo, las manos llegan a los anclajes del volante.
func _check_wheel() -> void:
	print("[88] Las manos llegan al volante")
	var coche = _coche()
	if coche == null:
		_check.call(false, "hay un vehículo libre para la prueba")
		return
	var boarding = _player.get("_boarding")
	# Otra rebanada puede dejarlo al volante: se baja antes de subir.
	if bool(boarding.call("busy")) or bool(boarding.call("driving")):
		_district.call("_exit_vehicle")
		await _esperar_hasta(func(): return not bool(_player.call("is_boarding")), TICKS_MAX)
	_player.set("active", true)
	_cerca_del_coche(coche)
	_district.call("_enter_vehicle", coche)
	await _esperar_hasta(func(): return bool(boarding.call("driving")), TICKS_MAX)
	await _esperar(16)
	var brazos = _ik().call("modificador_brazos")
	var esqueleto := _buscar_esqueleto(_player)
	var error := [1.0]
	var muestra := func():
		for i in 2:
			var indice := esqueleto.find_bone(String(brazos.get_end_bone_name(i)))
			var mano: Vector3 = esqueleto.global_transform \
				* esqueleto.get_bone_global_pose(indice).origin
			var nodo := brazos.get_node(brazos.get_target_node(i)) as Node3D
			error[0] = minf(error[0], mano.distance_to(nodo.global_position))
	brazos.modification_processed.connect(muestra)
	await _esperar(10)
	brazos.modification_processed.disconnect(muestra)
	_check.call(error[0] < 0.05, "las manos quedan en el volante (%.3f m)" % error[0])
	_check.call(float(_ik().call("influjo_brazos")) > 0.95, "el IK de brazos está al 100 % sentado")
	_district.call("_exit_vehicle")
	await _esperar_hasta(func(): return not bool(_player.call("is_boarding")), TICKS_MAX)


## [89] A pie, los tobillos bajan al suelo sin desplazarse de lado (medidos en el mismo cuadro del IK).
func _check_feet() -> void:
	print("[89] Los pies se apoyan en el suelo")
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")), TICKS_MAX)
	await _esperar(12)
	var ik = _ik()
	await _esperar_hasta(func(): return _pies_asentados(ik), 90)
	_check.call(float(ik.call("influjo_pies")) > 0.9, "el IK de piernas está activo en el suelo")
	await ik.call("modificador_brazos").modification_processed
	var objetivos: Array = ik.call("objetivos_pies")
	for i in 2:
		var tobillo := _mundo(_buscar_esqueleto(_player), "foot_l" if i == 0 else "foot_r")
		var destino: Vector3 = objetivos[i]
		var lateral := Vector2(destino.x - tobillo.x, destino.z - tobillo.z).length()
		_check.call(lateral < 0.02 and absf(destino.y - tobillo.y) <= 0.32,
			"el pie %d solo corrige la altura (%.2f m)" % [i + 1, destino.y - tobillo.y])


## [90] Correr inclina 5° hacia delante y girar balancea hasta 5°.
func _check_tilt() -> void:
	print("[90] Inclinación de 5° al correr y balanceo al girar")
	var suelo: Vector3 = _player.global_position
	_player.set_collision_enabled(false)
	_pulsar(KEY_SHIFT, true)
	_pulsar(KEY_W, true)
	await _esperar(50)
	var driver = _driver()
	var inclinacion := float(driver.call("inclinacion"))
	_check.call(inclinacion < deg_to_rad(-3.5) and inclinacion >= deg_to_rad(-5.2),
		"correr inclina el cuerpo %.1f°" % rad_to_deg(inclinacion))
	var visual := _visual()
	_check.call(absf(float(visual.rotation.x) - inclinacion) < 0.005,
		"la malla aplica la inclinación")
	_pulsar(KEY_W, false)
	_pulsar(KEY_D, true)
	var balanceo := 0.0
	var giro_inicio := Engine.get_physics_frames()
	while Engine.get_physics_frames() - giro_inicio < 30:
		balanceo = maxf(balanceo, absf(float(driver.call("balanceo"))))
		await _tree.process_frame
	_check.call(balanceo > deg_to_rad(1.0) and balanceo <= deg_to_rad(5.1),
		"girar en carrera balancea %.1f°" % rad_to_deg(balanceo))
	_pulsar(KEY_D, false)
	_pulsar(KEY_SHIFT, false)
	_player.global_position = suelo
	_player.velocity = Vector3.ZERO
	_player.set_collision_enabled(true)
	await _esperar(10)


## [91] El impulso de despegue dura 0,12 s y el aterrizaje 0,18 s.
func _check_jump() -> void:
	print("[91] Impulso de 0,12 s y aterrizaje de 0,18 s")
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")), TICKS_MAX)
	var visual := _visual()
	_pulsar(KEY_SPACE, true)
	var despegue: float = await _duracion_accion(visual, "jump", TICKS_MAX)
	_pulsar(KEY_SPACE, false)
	_check.call(despegue > 0.0 and absf(despegue - 0.12) <= TOLERANCIA,
		"el impulso de salto dura %.2f s" % despegue)
	var aterrizaje: float = await _duracion_accion(visual, "land", TICKS_MAX)
	_check.call(aterrizaje > 0.0 and absf(aterrizaje - 0.18) <= TOLERANCIA,
		"la recuperación de aterrizaje dura %.2f s" % aterrizaje)


## [92] Apuntar agachado no pisa el agachado: brazos IK en 0,18 s.
func _check_aim_crouch() -> void:
	print("[92] Apuntar agachado conserva Ctrl y sube los brazos")
	_player.call("toggle_crouch")
	await _esperar(4)
	var visual := _visual()
	_check.call(String(visual.call("current_action")) == "crouch", "Ctrl deja el clip de agachado")
	var armas := _player.find_child("WeaponSystem", true, false)
	armas.call("select_slot", 0)
	_raton(MOUSE_BUTTON_RIGHT, true)
	var arranque := Engine.get_physics_frames()
	var subida := -1.0
	while Engine.get_physics_frames() - arranque < TICKS_MAX:
		if String(visual.call("current_action")) != "crouch":
			break
		if float(_ik().call("influjo_brazos")) > 0.99:
			subida = (Engine.get_physics_frames() - arranque) / 60.0
			break
		await _tree.process_frame
	_check.call(String(visual.call("current_action")) == "crouch", "apuntar agachado mantiene el clip")
	_check.call(subida >= 0.0 and subida <= 0.22, "los brazos suben en %.2f s" % subida)
	_raton(MOUSE_BUTTON_RIGHT, false)
	await _esperar(20)
	_check.call(float(_ik().call("influjo_brazos")) < 0.1,
		"al dejar de apuntar los brazos vuelven a la pose")
	armas.call("select_slot", -1)
	_player.call("toggle_crouch")
	await _esperar(4)


## Duración de una acción medida en fotogramas de física (paso fijo).
func _duracion_accion(visual: Node3D, accion: String, limite: int) -> float:
	var inicio := -1
	var arranque := Engine.get_physics_frames()
	var previo := arranque  # último frame sin la acción: un tirón de varios ticks no acorta la medida
	while Engine.get_physics_frames() - arranque < limite:
		var actual := String(visual.call("current_action"))
		if inicio < 0 and actual == accion:
			inicio = previo + 1
		elif inicio >= 0 and actual != accion:
			return float(Engine.get_physics_frames() - inicio) / 60.0
		previo = Engine.get_physics_frames() if inicio < 0 else previo
		await _tree.process_frame
	if inicio >= 0:
		return float(Engine.get_physics_frames() - inicio) / 60.0
	return -1.0

func _ik() -> Node:
	var driver = _driver()
	return driver.get("_ik") if driver != null else null


func _driver() -> Node:
	return _player.get_node_or_null("AnimationDriver")


func _visual() -> Node3D:
	return _player.get_node_or_null("Visual") as Node3D


func _mundo(esqueleto: Skeleton3D, hueso: String) -> Vector3:
	var indice := esqueleto.find_bone(hueso)
	if indice < 0:
		return Vector3.ZERO
	return esqueleto.global_transform * esqueleto.get_bone_global_pose(indice).origin


func _buscar_esqueleto(nodo: Node) -> Skeleton3D:
	for hijo in nodo.get_children():
		if hijo is Skeleton3D:
			return hijo as Skeleton3D
		var encontrado := _buscar_esqueleto(hijo)
		if encontrado != null:
			return encontrado
	return null


func _coche():
	for node in _tree.get_nodes_in_group("vehicles"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not (node is VehicleBody3D) or node.get("controlled") == true:
			continue
		# Las patrullas (según las estrellas de pruebas previas) tienen IA propia y se mueven.
		if node.is_in_group("traffic") or node.is_in_group("wrecks") or node.is_in_group("police"):
			continue
		return node
	return null


func _cerca_del_coche(coche) -> void:
	var base: Basis = coche.global_transform.basis
	_player.global_position = coche.global_position \
		+ base * Vector3(-2.0, 0.0, 0.0) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_player.active = true


func _pulsar(tecla: int, presionada: bool) -> void:
	var evento := InputEventKey.new()
	evento.physical_keycode = tecla
	evento.pressed = presionada
	Input.parse_input_event(evento)


## ¿Ambos objetivos de pie están a una altura alcanzable del tobillo?
func _pies_asentados(ik: Node) -> bool:
	var objetivos: Array = ik.call("objetivos_pies")
	var esqueleto := _buscar_esqueleto(_player)
	for i in 2:
		var tobillo := _mundo(esqueleto, "foot_l" if i == 0 else "foot_r")
		if absf((objetivos[i] as Vector3).y - tobillo.y) > 0.32:
			return false
	return true


## Botón del ratón real: el apuntado lo decide weapon_ads, no el test.
func _raton(boton: int, presionado: bool) -> void:
	var evento := InputEventMouseButton.new()
	evento.button_index = boton
	evento.pressed = presionado
	Input.parse_input_event(evento)


## Las esperas cuentan fotogramas de física: el rig y el IK avanzan con ellos.
func _esperar(ticks: int) -> void:
	var inicio := Engine.get_physics_frames()
	while Engine.get_physics_frames() - inicio < ticks:
		await _tree.process_frame


func _esperar_hasta(condicion: Callable, limite: int) -> void:
	var inicio := Engine.get_physics_frames()
	while Engine.get_physics_frames() - inicio < limite and not bool(condicion.call()):
		await _tree.process_frame
