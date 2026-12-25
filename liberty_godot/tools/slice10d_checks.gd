extends Node
## Rebanada 10d: criterios F3. Subir y bajar del coche cinco veces sin atravesar
## geometría, recargar las siete armas con cargador, encadenar caminar-correr-
## apuntar-agacharse-saltar sin cortes y la muerte de peatón y jugador con
## ragdoll, respawn limpio al final.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const TICKS_MAX := 240
const CICLOS := 5
## La gravedad (índice 7) no gasta cargador: no se recarga.
const ARMAS := 7

var _tree: SceneTree = null
var _traffic := TrafficFreeze.new()
var _district: Node = null
var _check: Callable = Callable()
var _player: Node3D = null
var _signals: Node = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player") as Node3D
	_signals = tree.root.get_node_or_null("GlobalSignals")

func finished() -> bool:
	return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	add_child(preload("res://tools/ped_truce.gd").new())
	await _check_vehicle()
	await _check_reload()
	await _check_locomotion()
	await _check_death()
	_done = true

## [93] Cinco entradas y salidas seguidas, sin quedar dentro del volumen.
func _check_vehicle() -> void:
	print("[93] Entrar y salir del coche cinco veces sin atravesar geometría")
	var coche = _coche()
	_check.call(coche != null, "hay un vehículo libre para la prueba")
	if coche == null: return
	await _bajar()
	var boarding = _player.get("_boarding")
	if boarding == null:
		_check.call(false, "el jugador monta la secuencia de subida")
		return
	for ciclo in CICLOS:
		_traffic.freeze(_tree, coche)  # la salida fija el punto al empezar: un golpe metería el coche encima
		_cerca_del_coche(coche)
		_district.call("_enter_vehicle", coche)
		await _esperar_hasta(func(): return bool(boarding.call("driving")), TICKS_MAX)
		_check.call(bool(boarding.call("driving")) and not bool(boarding.call("busy")),
			"ciclo %d: la entrada llega al asiento" % (ciclo + 1))
		_traffic.freeze(_tree, coche)
		_district.call("_exit_vehicle")
		await _esperar_hasta(func(): return not bool(_player.call("is_boarding")), TICKS_MAX)
		_check.call(not bool(_player.call("is_boarding")) and not bool(boarding.call("driving")),
			"ciclo %d: la salida completa" % (ciclo + 1))
		var local: Vector3 = coche.global_transform.affine_inverse() * _player.global_position
		var distancia := _player.global_position.distance_to(coche.global_position)
		_check.call((absf(local.x) > 1.0 or absf(local.z) > 2.3) and distancia > 1.2,
			"ciclo %d: queda fuera del coche (x %.2f, z %.2f, %.2f m)"
				% [ciclo + 1, local.x, local.z, distancia])
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")), TICKS_MAX)
	_check.call(bool(_player.call("is_on_floor")), "al final el jugador vuelve a pisar el suelo")
	_traffic.thaw()


## [94] Las siete armas con cargador recargan su munición completa.
func _check_reload() -> void:
	print("[94] Las siete armas recargan el cargador")
	var arma = _player.get_node_or_null("WeaponSystem")
	_check.call(arma != null, "el jugador monta el sistema de armas")
	if arma == null:
		return
	var captura := [0, 0.0]
	var al_recargar := func(indice: int, duracion: float) -> void:
		captura[0] = indice
		captura[1] = duracion
	if not arma.is_connected("reloading", al_recargar):
		arma.connect("reloading", al_recargar)
	var armas: Array = arma.get("_weapons")
	for i in ARMAS:
		var datos: Dictionary = WeaponDefs.DEFS[i]
		arma.call("_switch_weapon", i)
		armas[i]["ammo_current"] = 1
		captura[0] = -1
		captura[1] = -1.0
		arma.call("_start_reload")
		var duracion := float(datos["reload_time"])
		_check.call(int(captura[0]) == i and absf(float(captura[1]) - duracion) < 0.001,
			"%s emite la recarga de %.2f s" % [String(datos["name"]), duracion])
		_check.call(bool(arma.get("_reloading")), "%s entra en recarga" % String(datos["name"]))
		arma.set("_reload_timer", 0.05)
		await _esperar_hasta(func(): return not bool(arma.get("_reloading")), 60)
		_check.call(int(armas[i]["ammo_current"]) == int(armas[i]["ammo_max"]),
			"%s recupera %d balas" % [String(datos["name"]), int(armas[i]["ammo_max"])])
	arma.call("_switch_weapon", 0)
	if arma.is_connected("reloading", al_recargar):
		arma.disconnect("reloading", al_recargar)
	_check.call(int(arma.get("_current_weapon")) == 0 and not bool(arma.get("_reloading")),
		"queda la pistola equipada y sin recarga pendiente")

## [95] Caminar, correr, apuntar, agacharse y saltar sin cortar la animación.
func _check_locomotion() -> void:
	print("[95] Caminar, correr, apuntar, agacharse y saltar sin cortes")
	var visual := _visual()
	var arbol := visual.get_node_or_null("AnimationTree") if visual != null else null
	_check.call(visual != null and arbol != null, "el rig manda sobre el AnimationTree")
	if visual == null or arbol == null:
		return
	await _bajar()
	# Cruce (-50, 25) con calle libre en los cuatro sentidos: tras [93] podía quedar contra un muro.
	_traffic.freeze(_tree)  # un coche del cruce frena al jugador y el blend no llega a carrera
	_player.global_position = Vector3(-50.0, 1.0, 25.0)
	_player.rotation = Vector3.ZERO  # por la calzada, no con el rumbo del coche de [93]
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")) \
		and String(visual.call("current_action")) == "", TICKS_MAX)
	_raton(MOUSE_BUTTON_RIGHT, false)
	_pulsar(KEY_W, true)
	await _esperar(50)
	var caminar := float(visual.call("blend_position"))
	_check.call(caminar > -0.5 and String(visual.call("current_action")) == "",
		"caminar lleva el blend a %.2f sin acción" % caminar)
	_check.call(_sin_corte(visual, arbol), "caminar no corta la animación")
	_traffic.freeze(_tree)
	_pulsar(KEY_SHIFT, true)
	await _esperar(45)
	await _esperar_hasta(func(): return float(visual.call("blend_position")) > 0.9, 15)
	var correr := float(visual.call("blend_position"))
	_check.call(correr > 0.9 and String(visual.call("current_action")) == "",
		"correr sube el blend a %.2f" % correr)
	_check.call(_sin_corte(visual, arbol), "correr no corta la animación")
	await _check_actions(visual)
	_traffic.thaw()

func _check_actions(visual: Node3D) -> void:  # apuntar, agacharse y saltar desde la carrera de [95]
	_raton(MOUSE_BUTTON_RIGHT, true)
	await _esperar_hasta(func(): return String(visual.call("current_action")) == "aim", 90)
	_check.call(String(visual.call("current_action")) == "aim", "clic derecho apunta sin cortar")
	_raton(MOUSE_BUTTON_RIGHT, false)
	await _esperar_hasta(func(): return String(visual.call("current_action")) == "", 90)
	_check.call(String(visual.call("current_action")) == "", "soltar deja de apuntar")
	_player.call("toggle_crouch")
	await _esperar(10)
	_check.call(String(visual.call("current_action")) == "crouch", "Ctrl agacha con su clip")
	_player.call("toggle_crouch")
	_pulsar(KEY_SHIFT, false)
	_pulsar(KEY_W, false)
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")), TICKS_MAX)
	_pulsar(KEY_SPACE, true)
	await _esperar_hasta(func(): return String(visual.call("current_action")) == "jump", 20)
	_check.call(String(visual.call("current_action")) == "jump", "Espacio salta sin cortar")
	_pulsar(KEY_SPACE, false)
	await _esperar_hasta(func(): return bool(_player.call("is_on_floor")), TICKS_MAX)
	_check.call(bool(_player.call("is_on_floor")), "el jugador vuelve al suelo de pie")

## [96] Peatón y jugador mueren dejando ragdoll, y el respawn deja el mundo limpio.
func _check_death() -> void:
	print("[96] La muerte intacta: peatón y jugador dejan ragdoll")
	var peaton = _peaton()
	_check.call(peaton != null, "hay un peatón caminando para la prueba")
	if peaton != null:
		var padre: Node = peaton.get_parent()
		var antes := _contar_ragdolls(padre)
		peaton.call("take_damage", 999.0, Vector3.UP * 4.0, false)
		await _esperar(30)
		_check.call(String(peaton.call("get_state")) == "dead", "el peatón muere con el daño")
		var despues := _contar_ragdolls(padre)
		_check.call(despues > antes and _buscar_ragdoll(padre) != null,
			"bajo el peatón aparece un ragdoll (%d)" % (despues - antes))
	if _signals == null:
		_check.call(false, "existe GlobalSignals para leer la muerte")
		return
	var escala := Engine.time_scale
	_check.call(is_equal_approx(escala, 1.0), "el mundo corre a velocidad normal antes de morir")
	_player.call("_die", Vector3.ZERO)
	await _esperar(20)
	_check.call(bool(_signals.get("is_player_dead")), "el jugador muere y lo anuncia GlobalSignals")
	_check.call(_player.get("_ragdoll") != null, "el jugador deja un ragdoll físico")
	Engine.time_scale = 1.0
	_player.call("_respawn")
	await _esperar_hasta(func(): return not bool(_signals.get("is_player_dead")), TICKS_MAX)
	_check.call(not bool(_signals.get("is_player_dead")) and not bool(_player.call("is_dead")),
		"el respawn deja al jugador vivo")
	Engine.time_scale = 1.0

## Baja de cualquier coche: otra rebanada puede dejarlo al volante.
func _bajar() -> void:
	var boarding = _player.get("_boarding")
	if boarding != null and (bool(boarding.call("busy")) or bool(boarding.call("driving"))):
		_district.call("_exit_vehicle")
		await _esperar_hasta(func(): return not bool(_player.call("is_boarding")), TICKS_MAX)
		if bool(boarding.call("driving")):
			var coche = boarding.get("_vehiculo")
			if is_instance_valid(coche):
				_player.call("leave_vehicle", coche)
			await _esperar_hasta(func(): return not bool(_player.call("is_boarding")), TICKS_MAX)
	_player.set("active", true)
	_player.set("velocity", Vector3.ZERO)

func _visual() -> Node3D:
	return _player.get_node_or_null("Visual") as Node3D

## Sin corte: hay acción o el árbol de locomoción sigue vivo.
func _sin_corte(visual: Node3D, arbol: Node) -> bool:
	return String(visual.call("current_action")) != "" or bool(arbol.active)


func _peaton():
	for node in _tree.get_nodes_in_group("pedestrians"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("get_state") and String(node.call("get_state")) == "walk":
			return node
	return null


func _contar_ragdolls(nodo: Node) -> int:
	var total := 0
	for hijo in nodo.get_children():
		if _es_ragdoll(hijo):
			total += 1
			continue
		total += _contar_ragdolls(hijo)
	return total


func _buscar_ragdoll(nodo: Node) -> Node:
	for hijo in nodo.get_children():
		if _es_ragdoll(hijo):
			return hijo
		var hallado := _buscar_ragdoll(hijo)
		if hallado != null:
			return hallado
	return null


func _es_ragdoll(nodo: Node) -> bool:
	return String(nodo.name).to_lower().contains("ragdoll") \
		or nodo is PhysicalBoneSimulator3D


func _coche():
	for node in _tree.get_nodes_in_group("vehicles"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not (node is VehicleBody3D) or node.get("controlled") == true:
			continue
		# Las patrullas (según las estrellas de pruebas previas) tienen IA propia y se mueven.
		if node.is_in_group("traffic") or node.is_in_group("wrecks") or node.is_in_group("police") \
				or node.global_position.y < -5.0 or node.linear_velocity.y < -2.0:  # uno cayendo bajo el mundo arrastra al jugador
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
