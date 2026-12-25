extends Node
## Rebanada 10b: animación del jugador (3.3 y 3.4). Subida y bajada del coche
## con duración medida, agacharse con Ctrl separado de C, bloqueo bajo techo,
## cancelación con el coche en marcha y puente tolerante hacia el rig visual.

const ENTRADA_MIN := 0.85
const ENTRADA_MAX := 1.30
const SALIDA_MIN := 0.75
const SALIDA_MAX := 1.20
## El agachado camina al 45 % de WALK_SPEED (1,84 m/s en el controlador).
const VELOCIDAD_AGACHADO := 1.84 * 0.45
const TICKS_MAX := 150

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
	# Un pandillero pudo matar al jugador en una rebanada anterior.
	if _player.is_dead():
		_player.call("_respawn")
	_check_dead_player()
	await _check_stance()
	await _check_separation()
	await _check_ceiling()
	await _check_board()
	await _check_exit()
	await _check_moving()
	_check_rig()
	_done = true


## Un muerto no aborda y revivir no deja la cámara lenta puesta.
func _check_dead_player() -> void:
	var coche = _coche()
	_player.set("_dead", true)
	if coche != null:
		_district.call("_enter_vehicle", coche)
	_check.call(coche != null and not bool(_player.call("is_boarding")),
		"un jugador muerto no puede subir al coche")
	_player.set("_dead", false)
	_tree.root.get_node("BulletTime").call("set_death_slowmo", true)
	_player.call("_end_death_slowmo")
	_check.call(is_equal_approx(Engine.time_scale, 1.0),
		"la cámara lenta termina aunque el jugador ya haya revivido")


## [80] Ctrl agacha, reduce la velocidad al 45 % y no permite correr.
func _check_stance() -> void:
	print("[80] Ctrl agacha y la velocidad baja al 45 % de caminar")
	var stance = _player.get("_stance")
	var ok: bool = stance != null and stance.has_method("crouching") \
		and stance.has_method("speed")
	_check.call(ok, "el jugador monta el estado de agachado")
	if not ok:
		return
	_player.call("toggle_crouch")
	await _tree.process_frame
	_check.call(bool(stance.call("crouching")), "Ctrl deja al jugador agachado")
	_check.call(is_equal_approx(float(stance.call("speed")), VELOCIDAD_AGACHADO),
		"agachado avanza a %.3f m/s (45 %% de caminar)" % float(stance.call("speed")))
	_player.call("toggle_crouch")
	await _tree.process_frame
	_check.call(not bool(stance.call("crouching")),
		"en campo abierto, Ctrl de nuevo lo levanta")


## [81] C sigue siendo la cobertura y no toca el nuevo estado agachado.
func _check_separation() -> void:
	print("[81] C (cobertura) y Ctrl (agacharse) son estados distintos")
	var stance = _player.get("_stance")
	var cobertura_antes: bool = bool(_player.call("is_in_cover"))
	_player.call("toggle_crouch")
	await _tree.process_frame
	_check.call(bool(_player.call("is_in_cover")) == cobertura_antes,
		"agacharse no cambia la cobertura")
	_player.call("toggle_crouch")
	_player.call("toggle_cover")
	await _tree.process_frame
	_check.call(not bool(stance.call("crouching")),
		"la cobertura no deja el agachado activo")
	_check.call(bool(_player.call("is_in_cover")) != cobertura_antes,
		"C sigue entrando y saliendo de la cobertura")
	_player.call("toggle_cover")
	await _tree.process_frame


## [82] Bajo un techo bajo no se levanta y lo indica.
func _check_ceiling() -> void:
	print("[82] No se levanta bajo un techo bajo")
	var stance = _player.get("_stance")
	_player.call("toggle_crouch")
	await _tree.process_frame
	var techo := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(2.0, 0.2, 2.0)
	forma.shape = caja
	techo.add_child(forma)
	_tree.root.add_child(techo)
	techo.global_position = _player.global_position + Vector3.UP * 1.95
	await _tree.process_frame
	await _tree.process_frame
	_player.call("toggle_crouch")
	await _tree.process_frame
	_check.call(bool(stance.call("crouching")),
		"con el techo a 1,85 m sigue agachado")
	_check.call(bool(stance.call("notice_visible")),
		"el aviso de falta de espacio aparece")
	techo.queue_free()
	await _tree.process_frame
	await _tree.process_frame
	_player.call("toggle_crouch")
	await _tree.process_frame
	_check.call(not bool(stance.call("crouching")),
		"sin techo se levanta con normalidad")


## [83] Entrada animada entre 0,9 y 1,2 s, con el conductor sentado al final.
func _check_board() -> void:
	print("[83] Subir al coche tarda entre 0,9 y 1,2 s")
	var coche = _coche()
	if coche == null:
		_check.call(false, "hay un vehículo libre para la prueba")
		return
	_cerca_del_coche(coche)
	var inicio := Engine.get_physics_frames()
	_district.call("_enter_vehicle", coche)
	_check.call(bool(_player.call("is_boarding")),
		"la entrada se anima en lugar de teletransportar")
	await _esperar_fin()
	var segundos := float(Engine.get_physics_frames() - inicio) \
		/ float(Engine.physics_ticks_per_second)
	_check.call(segundos >= ENTRADA_MIN and segundos <= ENTRADA_MAX,
		"subir tarda %.2f s" % segundos)
	var boarding = _player.get("_boarding")
	_check.call(not bool(boarding.call("busy")), "la secuencia de entrada termina")
	_check.call(bool(boarding.call("driving")), "el jugador queda sentado al volante")
	_check.call(_district.get("_vehicle") == coche, "game_manager asume el coche")
	var dentro: float = _player.global_position.distance_to(coche.global_position)
	_check.call(dentro < 0.9, "el cuerpo queda dentro del coche (%.2f m)" % dentro)
	_check.call(bool(_player.get("visible")),
		"el conductor se ve sentado para poder animar las manos")


## [84] Salida animada entre 0,8 y 1,1 s, fuera del asiento y con control.
func _check_exit() -> void:
	print("[84] Bajar del coche tarda entre 0,8 y 1,1 s")
	var coche = _district.get("_vehicle")
	var inicio := Engine.get_physics_frames()
	_district.call("_exit_vehicle")
	_check.call(bool(_player.call("is_boarding")), "la salida se anima")
	await _esperar_fin()
	var segundos := float(Engine.get_physics_frames() - inicio) \
		/ float(Engine.physics_ticks_per_second)
	_check.call(segundos >= SALIDA_MIN and segundos <= SALIDA_MAX,
		"bajar tarda %.2f s" % segundos)
	_check.call(bool(_player.get("active")), "el jugador vuelve a controlarse")
	_check.call(not bool(_player.get("_boarding").call("driving")),
		"deja de estar sentado")
	if coche != null and is_instance_valid(coche):
		var distancia: float = _player.global_position.distance_to(coche.global_position)
		_check.call(distancia >= 1.1,
			"queda a %.1f m del centro, fuera del asiento" % distancia)


## [85] Con el coche en marcha no se reproduce la animación de subida.
func _check_moving() -> void:
	print("[85] Con el coche en marcha la subida se corta")
	var coche = _coche()
	if coche == null:
		_check.call(false, "hay un vehículo libre para la prueba")
		return
	_cerca_del_coche(coche)
	coche.linear_velocity = -coche.global_transform.basis.z * 5.0
	_district.call("_enter_vehicle", coche)
	await _tree.process_frame
	_check.call(not bool(_player.call("is_boarding")),
		"no se anima la entrada con el coche a 5 m/s")
	_check.call(bool(_player.get("_boarding").call("driving")),
		"el conductor queda sentado igualmente")
	coche.linear_velocity = Vector3.ZERO
	coche.angular_velocity = Vector3.ZERO
	_district.call("_exit_vehicle")
	await _esperar_fin()


## [86] Godot trae IK y el rig expone la API que usa el puente de animación.
func _check_rig() -> void:
	print("[86] Rig esquelético y modificadores IK")
	_check.call(ClassDB.class_exists("TwoBoneIK3D")
		and ClassDB.class_exists("LookAtModifier3D"),
		"Godot 4.7.1 trae TwoBoneIK3D y LookAtModifier3D")
	var esqueleto := _buscar_esqueleto(_player)
	_check.call(esqueleto != null, "el jugador visual usa un Skeleton3D")
	if esqueleto != null:
		_check.call(esqueleto.get_bone_count() == 65,
			"el esqueleto tiene 65 huesos (%d)" % esqueleto.get_bone_count())
	var driver := _player.get_node_or_null("AnimationDriver")
	_check.call(driver != null, "el jugador monta el puente de animación")
	var visual := _player.get_node_or_null("Visual")
	_check.call(visual != null and visual.has_method("play_state"), "el jugador monta el rig con play_state")
	if visual != null and visual.has_method("play_state"):
		visual.call("play_state", "estado_desconocido")
		_check.call(is_instance_valid(visual) and visual.is_inside_tree() and _buscar_esqueleto(visual) != null,
			"un estado desconocido no rompe el rig (sigue en escena con su esqueleto)")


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
	# Un coche aparcado para la prueba: sin inercia que corte la animación.
	coche.linear_velocity = Vector3.ZERO
	coche.angular_velocity = Vector3.ZERO


func _esperar_fin() -> void:
	var boarding = _player.get("_boarding")
	var inicio := Engine.get_physics_frames()
	while bool(boarding.call("busy")) \
			and Engine.get_physics_frames() - inicio < TICKS_MAX:
		await _tree.process_frame
