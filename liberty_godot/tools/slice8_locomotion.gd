extends RefCounted  # Rebanada 8, pasos [41f]–[41h]: locomoción (LocomotionGait), peatones (NpcInteraction, NpcTalk) y coches civiles (VehicleAccess). Lo que tira de autoloads se carga en tiempo real.
const Gait := preload("res://scripts/player/locomotion_gait.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const PhysicsBubble := preload("res://scripts/vehicle/physics_bubble.gd")
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
var _tree: SceneTree = null
var _district: Node = null
var _player = null
var _ws = null
var _check: Callable = Callable()
var _reactions: GDScript = null
var _npc = null
var _peds: Array[Node] = []
var _a = null
var _talk_spot := Vector3.ZERO
var _car = null
var _car_home := Transform3D()
var _player_home := Vector3.ZERO
var _car_spot := Vector3.ZERO
var _wall: StaticBody3D = null
var _traffic := TrafficFreeze.new()
var _parked_waited := 0.0
func setup(tree: SceneTree, district: Node, player, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_player = player
	_check = check_cb
	if _player != null: _ws = _player.get_node_or_null("WeaponSystem")
	if _district != null: _npc = _district.get_node_or_null("Slice7World/NpcInteraction")
	_reactions = load("res://scripts/combat/melee_reactions.gd")
func steps() -> Array:
	return [[gait_step, 0.0], [npc_spawn_step, 0.25], [npc_talk_step, 0.6], [npc_hold_step, 0.05],
		[npc_stagger_step, 0.25], [npc_threat_step, 0.1], [car_board_step, 1.4], [car_wall_step, 0.1],
		[car_exit_step, 1.3], [car_parked_step, 0.1], [car_restore_step, 0.0]]
func gait_step() -> void:
	print("[41f] Locomoción: zancada continua, giro y asentamiento según rapidez y apoyo")
	var salto := absf(Gait.zancada(6.21, false) - Gait.zancada(6.19, false))
	_check.call(is_equal_approx(Gait.zancada(Gait.RAPIDEZ_PASEO, false), Gait.ZANCADA_PASEO)
		and is_equal_approx(Gait.zancada(Gait.RAPIDEZ_ESPRINT, false), Gait.ZANCADA_CARRERA)
		and salto < 0.01, "la zancada pasa de paseo a carrera sin saltos (%.3f m)" % salto)
	var creciente := true
	var previa := 0.0
	for i in range(1, 19):
		var cadencia := Gait.cadencia(i * 0.5, false)
		creciente = creciente and cadencia > previa
		previa = cadencia
	_check.call(creciente and Gait.cadencia(0.0, false) == 0.0, "la cadencia de pasos crece con la rapidez")
	var huecos := true
	for v in [0.5, 1.84, 4.0, 9.0]:
		var h := Gait.hueco_paso(v)
		huecos = huecos and h >= Gait.HUECO_MIN and h <= Gait.HUECO_MAX and h < 1.0 / Gait.cadencia(v, false)
	_check.call(huecos and Gait.hueco_paso(9.0) < Gait.hueco_paso(1.84),
		"el hueco entre pisadas es más corto al correr y nunca tapa un paso")
	_check.call(Gait.silencio_tras_aire(0.05) == 0.0 and Gait.silencio_tras_aire(0.5) == Gait.SILENCIO_ATERRIZAJE,
		"solo tras un salto real se calla la pisada que pisaría el aterrizaje")
	_check.call(Gait.giro(1.84, true) > Gait.giro(9.0, true) and Gait.giro(9.0, true) > Gait.giro(9.0, false),
		"el cuerpo gira rápido al pasear, más ancho al esprintar y casi nada en el aire")
	_check.call(Gait.asentamiento(0.0, true) > Gait.asentamiento(5.0, true)
		and Gait.asentamiento(5.0, true) > Gait.asentamiento(5.0, false), "la inclinación se asienta antes en parado")
	if _player == null: return
	_check.call(_ws != null and _ws.current_slot() == WeaponSlots.UNARMED, "el protagonista sigue con las manos libres")
	_check.call(_player.is_on_floor(), "el protagonista está apoyado en el suelo")
	_audio_check()
	_visual_turn()
	_settle()
func _audio_check() -> void:
	var audio = null
	for child in _player.get_children():
		if child.get_script() != null and String(child.get_script().resource_path).ends_with("player_audio.gd"):
			audio = child
	for v in [2.0, 6.2, 9.0]:  # una zancada distinta anula el audio y falla el chequeo
		audio = audio if audio != null and is_equal_approx(audio._zancada(v), Gait.zancada(v, false)) else null
	_check.call(audio != null, "el audio de pasos usa la misma zancada que la locomoción")
func _visual_turn() -> void:
	var yaw: float = _player._visual_yaw
	var lado: Vector3 = _player.global_basis.x
	var giros: Array[float] = []
	for rapidez in [Gait.RAPIDEZ_PASEO, Gait.RAPIDEZ_ESPRINT]:
		_player._visual_yaw = 0.0
		_player.velocity = lado * rapidez
		_player._update_visual(0.05)
		giros.append(absf(_player._visual_yaw))
	_player.velocity = Vector3.ZERO
	_player._visual_yaw = yaw
	_player._update_visual(0.0)
	var esperado := PI * 0.5 * (1.0 - exp(-Gait.giro(Gait.RAPIDEZ_PASEO, true) * 0.05))
	_check.call(absf(giros[0] - esperado) < 0.002 and giros[0] > giros[1],
		"la malla encara la marcha según la rapidez (%.3f / %.3f rad)" % [giros[0], giros[1]])
func _settle() -> void:
	var driver = _player.get_node_or_null("AnimationDriver")
	if driver == null:
		_check.call(false, "el protagonista monta AnimationDriver")
		return
	var visual = driver.get("_visual")
	if visual == null: return
	driver._yaw_previo = visual.rotation.y
	driver._inclinacion = 0.2
	driver._balanceo = 0.1
	driver._inclinar(0.1)
	var esperado := 0.2 * exp(-Gait.asentamiento(0.0, true) * 0.1)
	_check.call(absf(driver._inclinacion - esperado) < 0.001,
		"parado, la inclinación se asienta con LocomotionGait (%.3f rad)" % driver._inclinacion)
	for i in 20:
		driver._inclinar(0.1)
	_check.call(absf(visual.rotation.x) < 0.001 and absf(visual.rotation.z) < 0.001,
		"con las manos libres y parado queda erguido, en pose natural")
	var fx = driver.get("_fx")
	if fx == null: return
	fx._aire = 0.5
	var silencio: float = fx._aterrizaje(0.016)
	fx._aire = 0.05
	var corto: float = fx._aterrizaje(0.016)
	_check.call(is_equal_approx(silencio, Gait.SILENCIO_ATERRIZAJE) and corto == 0.0 and fx._aire == 0.0,
		"al aterrizar de un salto se calla una pisada, un bache no")
func npc_spawn_step() -> void:
	print("[41g] Interacción contextual con peatones y bloqueo en stagger/knockdown/muerto")
	_check.call(_npc != null, "el mundo monta NpcInteraction")
	if _npc == null or _player == null: return
	_traffic.freeze(_tree)  # que ningún coche atropelle al peatón de la prueba
	_traffic.calm(_tree)  # ni un disparo o una tormenta ambiental lo haga huir
	_ws.select_slot(WeaponSlots.UNARMED)
	_a = _spawn(_front(1.2))
func npc_talk_step() -> void:
	if _npc == null or _a == null: return
	_check.call(_traffic.nearest_alone(_tree, _npc, _player, _peds) == _a and _a.get_state() == "walk", "el peatón cercano es interactuable")
	_ws.select_slot(WeaponDefs.PISTOL)
	var armado: String = _npc.get_prompt(_player)
	_ws.select_slot(WeaponSlots.UNARMED)
	_check.call(armado == _npc.PROMPT_THREATEN and _npc.get_prompt(_player) == _npc.PROMPT_TALK,
		"el aviso es «Hablar» desarmado e «Intimidar» con un arma (%s)" % armado)
	_player.active = false
	var conduciendo: String = _npc.get_prompt(_player)
	_player.active = true
	_check.call(conduciendo == "", "sin aviso de peatones mientras se conduce o se sube a un coche")
	var linea: String = _npc.interact(_player)
	_check.call(_npc.LINES.has(linea) and _a.has_meta(&"talk_t"), "hablar detiene al peatón con una frase (%s)" % linea)
	_talk_spot = _a.global_position
func npc_hold_step() -> void:
	if _a == null: return
	var d: Vector3 = _a.global_position - _talk_spot
	_check.call(_a.has_meta(&"talk_t") and Vector2(d.x, d.z).length() < 0.15,
		"el peatón se queda quieto mientras habla (%.2f m)" % Vector2(d.x, d.z).length())
	_check.call(_npc.nearest(_player) != _a, "no se puede volver a hablar con quien ya está hablando")
	_reactions.apply(_a, _player.global_basis.x * 2.0, false)
func npc_stagger_step() -> void:
	if _a == null: return
	_check.call(not _a.has_meta(&"talk_t"), "un golpe corta la charla")
	_check.call(_reactions.is_staggered(_a) and not _npc.eligible(_a) and _npc.nearest(_player) != _a,
		"un peatón aturdido (stagger) no es interactuable")
	_reactions.apply(_a, _player.global_basis.x * 2.0, true)
	_check.call(_reactions.is_knocked(_a) and not _npc.eligible(_a), "un peatón derribado (knockdown) no es interactuable")
func npc_threat_step() -> void:
	if _a == null: return
	var b = _spawn(_front(1.0) - _player.global_basis.x * 0.8)  # aquí mismo: en 0,25 s se alejaba o lo atropellaba un coche
	_ws.select_slot(WeaponDefs.PISTOL)
	var cercano = _traffic.nearest_alone(_tree, _npc, _player, _peds)
	var texto: String = _npc.interact(_player)
	_ws.select_slot(WeaponSlots.UNARMED)
	_check.call(cercano == b and texto == _npc.THREAT_MESSAGE and b.get_state() == "flee" and not _npc.eligible(b),
		"intimidar con un arma hace huir al peatón, que deja de ser interactuable (%s, %s, %s)" % [cercano, b.get_state(), b.global_position - _player.global_position])
	_a.die(Vector3.ZERO, false)
	_check.call(_a.get_state() == "dead" and not _npc.eligible(_a), "un peatón muerto no es interactuable")
	var signals := _tree.root.get_node_or_null("GlobalSignals")
	signals.is_player_dead = true
	var muerto: String = _npc.get_prompt(_player)
	signals.is_player_dead = false
	_check.call(muerto == "", "sin aviso de peatones con el jugador muerto")
	for ped in _peds:
		if is_instance_valid(ped): ped.queue_free()
	_peds.clear()
	_a = null
func car_board_step() -> void:
	_traffic.thaw()
	print("[41h] Subir y bajar de un coche civil: controlled, aparcado y puerta libre")
	_wreck_checks()
	_car = _free_car()
	_check.call(_car != null and _district != null, "hay un coche civil con caja de cambios libre")
	if _car == null or _district == null: return
	_car_home = _car.global_transform
	_player_home = _player.global_position
	_traffic.freeze(_tree, _car)  # que ningún otro coche embista al de la prueba
	PhysicsBubble.release(_car)  # congelado a más de 55 m guarda su velocidad de crucero y subir se la devolvería
	_car.global_transform = Transform3D(Basis(Vector3.UP, _player.global_rotation.y),  # derecho, con el rumbo del jugador
		_player.global_position + _flat(_player.global_basis.x) * 3.5 + Vector3.UP * 0.4)
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	if _car.has_node(^"TheftReaction"): _car.get_node(^"TheftReaction").set_reaction("none")  # sin pánico (30%): 8000N mueven el coche
	_player.global_position = _car.global_position + _car.global_basis * Vector3(-2.0, -0.3, 0.0)
	_check.call(VehicleAccess.can_board(_car), "se puede subir a un coche civil vivo")
	_district.call("_enter_vehicle", _car)
	_check.call(_car.controlled == true and _car.is_in_group(&"player_vehicle") and not _car.has_meta(VehicleAccess.PARKED)
		and _car.engine_force == 0.0 and _car.brake == 0.0, "al subir, el jugador toma el control con motor y freno limpios")
	_check.call(not VehicleAccess.can_board(_car), "no se puede volver a subir a un coche ya conducido")
func car_wall_step() -> void:
	if _car == null: return
	_check.call(_district.get("_vehicle") == _car and not bool(_player.call("is_boarding")), "el jugador queda al volante")
	_wall = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 1.6, 1.2)
	shape.shape = box
	_wall.add_child(shape)
	_tree.root.add_child(_wall)
	_wall.global_position = _car.to_global(Vector3(-1.75, 1.0, 0.42))
func car_exit_step() -> void:
	if _car == null: return
	_check.call(VehicleAccess.exit_side(_car, _player) == -1.0, "con la puerta del conductor tapada sale por la derecha")
	_district.call("_exit_vehicle")
	var boarding = _player.get("_boarding")
	_check.call(boarding != null and boarding.exit_side() == -1.0, "la bajada usa la puerta libre")
	_car_spot = _car.global_position
func car_parked_step() -> Variant:
	if _car == null: return null
	if _car.brake != VehicleAccess.PARK_BRAKE and _parked_waited < 0.25:
		_parked_waited += 0.1
		return &"retry"
	var d: Vector3 = _car.global_position - _car_spot
	_check.call(not bool(_player.call("is_boarding")) and _car.to_local(_player.global_position).x > 0.5,
		"el jugador baja por el lado derecho del coche")
	_check.call(_car.controlled == false and not _car.is_in_group(&"player_vehicle") and _car.has_meta(VehicleAccess.PARKED)
		and _car.brake == VehicleAccess.PARK_BRAKE and _car.engine_force == 0.0,
		"al bajar, el coche civil queda aparcado con freno de mano (asentamiento de tráfico)")
	_check.call(Vector2(d.x, d.z).length() < 0.75, "la IA de tráfico no se lleva el coche robado (%.2f m)" % Vector2(d.x, d.z).length())
	_wall.queue_free()
	_wall = null
	return null
func car_restore_step() -> void:
	if _car == null: return
	_check.call(VehicleAccess.exit_side(_car, _player) == 1.0, "con la puerta libre se baja por el lado del conductor")
	var lejos := Node3D.new()
	_tree.root.add_child(lejos)
	lejos.global_position = _car.global_position + Vector3(500.0, 0.0, 0.0)
	var sigue := VehicleAccess.parked(_car, lejos, 180.0)
	lejos.queue_free()
	_check.call(not sigue and not _car.has_meta(VehicleAccess.PARKED), "lejos del jugador el coche vuelve al tráfico")
	_car.global_transform = _car_home
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_player.global_position = _player_home
	_car = null
	_traffic.thaw()
func _wreck_checks() -> void:  # Coches sin ningún soporte de control (ni `controlled`, ni `VehicleHealth`, ni `speed_kmh()`), siniestrados o sin vida: nada de subir ni de errores.
	var bare := VehicleBody3D.new()
	_tree.root.add_child(bare)
	bare.add_to_group(&"player_vehicle")
	VehicleAccess.release(bare, 900.0)
	_check.call(bare.brake == 900.0 and not bare.is_in_group(&"player_vehicle") and not VehicleAccess.can_board(bare),
		"soltar un vehículo sin `controlled` no falla, lo deja frenado y sin poder subir (GD-1)")
	var health := GDScript.new()
	health.source_code = "extends Node\nvar health := 0.0\n"
	health.reload()
	var salud := Node.new()
	salud.name = "VehicleHealth"
	salud.set_script(health)
	bare.add_child(salud)
	var muerto := VehicleAccess.can_board(bare)
	salud.free()
	bare.add_to_group(&"wrecks")
	_district.call("_enter_vehicle", bare)
	_check.call(not muerto and not VehicleAccess.can_board(bare) and _district.get("_vehicle") == null,
		"no se sube a un coche sin vida ni a la chatarra")
	bare.queue_free()
	var truck: VehicleBody3D = (load("res://scripts/police/armored_truck.gd") as GDScript).new()
	_tree.root.add_child(truck)
	_check.call(not VehicleAccess.can_board(truck), "no se sube al blindado policial (GD-1)")
	truck.queue_free()
func _free_car():
	var best = null
	var best_d := INF
	for node in _tree.get_nodes_in_group(&"traffic"):
		if not (node is VehicleBody3D) or node.get(&"drivetrain") == null or not VehicleAccess.can_board(node): continue
		if node.has_node(^"VehicleHealth") and node.get_node(^"VehicleHealth").is_burning(): continue  # explotaría a mitad de la prueba
		var d: float = node.global_position.distance_squared_to(_player.global_position)
		if d < best_d and not node.has_meta(VehicleAccess.PARKED) and node.get(&"controlled") == false:
			best_d = d
			best = node
	return best
func _spawn(position: Vector3) -> Node:
	var ped: Node3D = (load(PED_SCENE) as PackedScene).instantiate()
	_player.get_parent().add_child(ped)
	ped.global_position = position
	_peds.append(ped)
	_tree.root.get_node("GlobalSignals").shots_fired_recently = false  # disparos de pasos previos lo harían huir
	if _npc != null: _npc.set(&"_count", -1)  # la caché de nearest() solo mira el tamaño del grupo: entra uno y sale otro, y no ve al nuevo
	for child in ped.get_children():  # peatón sereno: sin miedo ni violencia recordada
		if child.has_method(&"set_traits"):
			child.set_traits(0.0, 0.0, 0.0)
			child.get(&"_memory").clear()
	return ped
func _front(distance: float) -> Vector3:
	return _player.global_position - _flat(_player.global_basis.z) * distance
func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()
