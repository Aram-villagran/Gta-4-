extends SceneTree
## Prueba funcional headless de la Rebanada 2: distrito, tráfico, peatones, combate, policía y club.
## Uso: godot --headless --path liberty_godot -s res://tools/slice2_smoke.gd
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const SliceRegistry := preload("res://tools/slice_registry.gd")
## Total exacto esperado: si falta una (un "return" temprano), debe fallar.
const EXPECTED_CHECKS := 1775
## Etapa sin avanzar en este tiempo (await colgado) falla en vez de colgar CI.
const STAGE_TIMEOUT_SEC := 30.0
var _district: Node = null
var _signals: Node = null
var _money: Node = null
var _wanted: Node = null
var _checks := 0
var _fails: Array[String] = []
var _stage := 0
var _stage_time := 0.0
var _vehicle = null
var _ped = null
var _money_before := 0
var _garage: Node3D = null
var _garage_car = null
var _garage_health = null
var _slices: Array = []
## 13/14 encadenan muchas rebanadas: vigilan progreso (checks nuevos), no tiempo total de etapa, o la suite entera dispararía el timeout.
var _last_check_count := 0
var _idle_time := 0.0
func _initialize() -> void:
	_district = load("res://scenes/world/corridor.tscn").instantiate()
	root.add_child(_district)
func _process(delta: float) -> bool:
	if _signals == null:
		_bind_autoloads()
		if _signals == null:
			return false
	_stage_time += delta
	if _stage >= 13:
		if _checks != _last_check_count:
			_last_check_count = _checks
			_idle_time = 0.0
		else:
			_idle_time += delta
		if _idle_time >= STAGE_TIMEOUT_SEC:
			_check(false, "etapa %d sin comprobaciones nuevas en %.0fs (await colgado o condición nunca cumplida)" % [_stage, STAGE_TIMEOUT_SEC])
			_finish()
			return true
	elif _stage_time >= STAGE_TIMEOUT_SEC:
		_check(false, "etapa %d avanza antes de %.0fs (await colgado o condición nunca cumplida)" % [_stage, STAGE_TIMEOUT_SEC])
		_finish()
		return true
	return _run_stage(delta)
func _advance(step: Callable) -> void:
	step.call()
	_next_stage()
func _run_stage(delta: float) -> bool:  # 0-12: escenario base. 13/14: rebanadas registradas (--suite).
	if _stage == 0 and _stage_time >= 0.3 and _district.get_node("CityStreaming").is_settled(): _advance(_stage_initial_world)
	elif _stage == 1 and _stage_time >= 0.2: _advance(_stage_shots_and_panic)
	elif _stage == 2 and _stage_time >= 0.2: _advance(_stage_damage_vehicle)
	elif _stage == 3 and _stage_time >= 0.2: _advance(_stage_burning)
	elif _stage == 4 and (_stage_time >= 8.0 or (_vehicle != null and not is_instance_valid(_vehicle))): _advance(_stage_vehicle_exploded)
	elif _stage == 5 and _stage_time >= 0.2: _advance(_stage_kill_pedestrian)
	elif _stage == 6 and _stage_time >= 0.2: _advance(_stage_money_and_wanted)
	elif _stage == 7 and _stage_time >= 8.0: _advance(_stage_police)
	elif _stage == 8: _advance(_stage_club)
	elif _stage == 9: _advance(_stage_garage_setup)
	elif _stage == 10 and (_stage_time >= 3.0 or (_garage_health != null and not _garage_health.is_damaged())): _advance(_stage_garage_result)
	elif _stage == 11: _advance(_stage_bullet_time)
	elif _stage == 12: _advance(_build_slices)
	elif _stage == 13:
		if _advance_slices(delta): _next_stage()
	elif _stage == 14 and _advance_slices(delta):
		_finish()
		return true
	return false
func _bind_autoloads() -> void:
	_signals = root.get_node_or_null("GlobalSignals")
	_money = root.get_node_or_null("GlobalMoney")
	_wanted = root.get_node_or_null("WantedManager")
	if _signals != null: preload("res://tools/smoke_player_guard.gd").watch(self)
func _next_stage() -> void:
	_stage += 1
	_stage_time = 0.0
func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_fails.append(label)
	print("  OK   " + label if condition else "  FALLO " + label)
func _build_slices() -> void:  # Monta las rebanadas tras audio/consola.
	_stage_audio_and_console()
	for script in _scripts_for_suite():
		var node: Variant = Node.new()
		node.set_script(script)
		root.add_child(node)
		node.bind(self, _district, Callable(self, "_check"))
		_slices.append(node)
## Scripts del registro según --suite (sin filtro: todo el registro). El filtro compara sin mayúsculas contra la ruta del script.
func _scripts_for_suite() -> Array:
	var needle := ""
	var args: Array = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in args.size():
		var arg := String(args[i])
		if arg == "--suite" and i + 1 < args.size():
			needle = String(args[i + 1]).to_lower()
		elif arg.begins_with("--suite="):
			needle = arg.trim_prefix("--suite=").to_lower()
	if needle.is_empty():
		return SliceRegistry.LIST
	var picked: Array = []
	for script in SliceRegistry.LIST:
		if String(script.resource_path).to_lower().contains(needle):
			picked.append(script)
	return picked
## Avanza las rebanadas en orden (las dos primeras juntas) y devuelve true cuando todas terminaron, o si no hay ninguna montada.
func _advance_slices(delta: float) -> bool:
	for i in _slices.size():
		if _slices[i].finished():
			continue
		if i >= 2 and not _slices[i - 1].finished():
			break
		_slices[i].advance(delta)
	for slice in _slices:
		if not slice.finished():
			return false
	return true
func _stage_initial_world() -> void:
	print("[1] Mundo poblado")
	var traffic: Array = get_nodes_in_group("traffic")
	var peds: Array = get_nodes_in_group("pedestrians")
	var player = get_first_node_in_group("player")
	_check(traffic.size() >= 8, "tráfico instanciado (%d)" % traffic.size())
	_check(peds.size() >= 20, "peatones instanciados (%d)" % peds.size())
	_check(player != null, "jugador presente y en el grupo player")
	_vehicle = traffic[0] if not traffic.is_empty() else null
	_ped = _nearest(peds)  # los lejanos duermen y no saben quién es el jugador
func _nearest(nodes: Array) -> Node:
	var at: Vector3 = get_first_node_in_group("player").global_position
	nodes.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return null if nodes.is_empty() else nodes[0]
func _stage_shots_and_panic() -> void:
	print("[2] Disparos provocan pánico en el tráfico")
	if _vehicle == null: return _check(false, "hay un vehículo civil para probar")
	_signals.emit_shot(_vehicle.global_position, 0)
	_check(_vehicle._panic_timer > 0.0, "el vehículo cercano entra en pánico")
func _stage_damage_vehicle() -> void:
	print("[3] Daño progresivo al vehículo")
	if _vehicle == null:
		_check(false, "hay un vehículo para dañar")
		return
	var health = _vehicle.get_node_or_null("VehicleHealth")
	_check(health != null, "el vehículo expone VehicleHealth")
	if health == null: return
	# Sin bomberos en esta ventana: el coche debe arder y explotar por sí solo.
	# El camión sale por señal, no por _process: hay que desconectar el aviso.
	var emergency = _district.get_node_or_null("EmergencyServices")
	var fire_cb := Callable(emergency, "_on_vehicle_fire")
	if emergency != null and _signals.vehicle_fire_started.is_connected(fire_cb):
		_signals.vehicle_fire_started.disconnect(fire_cb)
	DamageUtil.apply(_vehicle, 70.0, Vector3.ZERO, true)
	_check(health.health <= 40.0, "la salud del vehículo baja tras impactos (%.0f)" % health.health)
func _stage_burning() -> void:
	print("[4] El vehículo arde y prepara la explosión")
	if _vehicle == null or not is_instance_valid(_vehicle): return
	var health = _vehicle.get_node_or_null("VehicleHealth")
	if health == null: return _check(false, "el vehículo conserva su VehicleHealth")
	_check(health._burning, "el motor arde y arranca la cuenta atrás")
func _stage_vehicle_exploded() -> void:
	print("[5] El vehículo explota y queda carbonizado")
	_check(is_instance_valid(_vehicle) and _vehicle.is_in_group("wrecks"), "el vehículo destruido queda como chatarra en la escena")
func _stage_kill_pedestrian() -> void:
	print("[6] Peatón abatido con ragdoll y dinero")
	var emergency = _district.get_node_or_null("EmergencyServices")
	var fire_cb := Callable(emergency, "_on_vehicle_fire")
	if emergency != null and not _signals.vehicle_fire_started.is_connected(fire_cb):
		_signals.vehicle_fire_started.connect(fire_cb)
	if _ped == null or not is_instance_valid(_ped):
		_ped = _nearest(get_nodes_in_group("pedestrians"))
	if _ped == null: return _check(false, "hay un peatón vivo")
	_money_before = _money.money
	DamageUtil.apply(_ped, 100.0, Vector3(4, 2, 0), true)
	_check(_ped.get_state() == "dead", "el peatón muere al recibir el impacto")
	_check(_ped._collision_shape.disabled, "el cuerpo deja de colisionar (ragdoll activo)")
func _stage_money_and_wanted() -> void:
	print("[7] Dinero recogible y nivel de búsqueda")
	var pickups: Array = get_nodes_in_group("money_pickups")
	_check(pickups.size() > 0, "el peatón suelta dinero ($) al morir")
	if pickups.size() > 0:
		pickups[0]._on_body_entered(get_first_node_in_group("player"))
	_check(_money.money > _money_before, "el dinero recogido sube el saldo")
	_check(_wanted.stars >= 1, "matar a un civil sube las estrellas (%d)" % _wanted.stars)
func _stage_police() -> void:
	print("[8] Respuesta policial")
	var patrols: Array = get_nodes_in_group("police")
	_check(patrols.size() >= 1, "aparecen patrullas con búsqueda activa (%d)" % patrols.size())
	_isolate_player()
func _stage_club() -> void:
	print("[9] Club nocturno The Triangle")
	var club_scene: PackedScene = load("res://scenes/interior/nightclub.tscn")
	_check(club_scene != null, "la escena del club carga")
	if club_scene == null: return
	var club = club_scene.instantiate()
	root.add_child(club)
	club.setup(get_first_node_in_group("player"))
	_check(club.get_node_or_null("BarCounter") != null and club.has_method("interact"), "el club construye la barra y expone interacción")
	club.free()
func _stage_garage_setup() -> void:
	print("[10] Taller Pay 'n' Spray")
	# El taller lo monta poi_world_spawner.gd: se toma el generado más cercano al jugador.
	_garage = _nearest(_district.find_children("PayNSpray*", "", true, false))
	_check(_garage != null, "el taller existe en la escena")
	if _garage == null: return
	_money.add(400)
	_wanted.set_stars(3)
	_garage_car = load("res://scenes/vehicle/sedan.tscn").instantiate()
	_garage_car.add_child(preload("res://tools/ped_truce.gd").new())  # si un pandillero mata al jugador, el hospital altera el cobro
	_district.add_child(_garage_car)
	_garage_car.global_position = _garage.global_position + Vector3(0.0, 1.0, 0.0)
	_garage_car.freeze = true
	# Pay 'n' Spray solo repara el coche del jugador (regla de seguridad).
	_garage_car.add_to_group("player_vehicle")
	DamageUtil.apply(_garage_car, 70.0, Vector3.ZERO, false)
	_garage_health = _garage_car.get_node_or_null("VehicleHealth")
	_check(_garage_health != null and _garage_health.is_damaged(), "el vehículo aparca en el taller con daños")
	_money_before = _money.money
func _stage_garage_result() -> void:
	if _garage_health == null or not is_instance_valid(_garage_car):
		_check(false, "el vehículo reparado sigue en la escena")
		return
	_check(not _garage_health.is_damaged(), "la salud vuelve al 100 %% (%d)" % _garage_health.health)
	_check(_money.money == _money_before - 150 and _garage.price() == 150, "el taller de Chihuahua cobra $150")
	_check(_wanted.stars == 0, "el taller baja hasta 3 niveles el Código de Despacho (%d)" % _wanted.stars)
	_check(_garage.get_prompt().contains("reparado"), "el taller anuncia la reparación")
	# Limpieza: el coche deja de ser del jugador para no arrastrar estado.
	_garage_car.remove_from_group("player_vehicle")
	_garage_car.queue_free()
func _stage_bullet_time() -> void:
	print("[11] Tiempo bala")
	var bullet = root.get_node_or_null("BulletTime")
	_check(bullet != null, "autoload BulletTime disponible")
	if bullet == null: return
	bullet.toggle_active()
	_check(bullet.active and is_equal_approx(Engine.time_scale, 0.35), "el tiempo se ralentiza a 0,35 (%.2f)" % Engine.time_scale)
	var world_env = _district.get_node_or_null("WorldEnvironment")
	_check(world_env != null and is_equal_approx(world_env.environment.adjustment_saturation, 0.35), "el filtro desatura la escena")
	bullet.toggle_active()
	_check(not bullet.active and is_equal_approx(Engine.time_scale, 1.0), "al desactivarlo vuelve a velocidad normal")
func _stage_audio_and_console() -> void:
	print("[12] Audio procedural y consola de trucos")
	var sfx = root.get_node_or_null("SfxManager")
	_check(sfx != null, "autoload SfxManager disponible")
	if sfx != null:
		_check(sfx._streams.size() >= 5, "se sintetizan los 5 efectos base (%d)" % sfx._streams.size())
		sfx.play_gunshot(1, Vector3.ZERO)
		sfx.play_explosion(Vector3.ZERO)
		sfx.play_money(Vector3.ZERO)
	var console = _district.get_node_or_null("CheatConsole")
	_check(console != null, "la consola de trucos existe")
	if console == null: return
	_check(console.execute("ammo").contains("Munición"), "el truco de munición responde")
	var before: int = get_nodes_in_group("vehicles").size()
	console.execute("car")
	_check(get_nodes_in_group("vehicles").size() > before, "el truco car invoca un vehículo")
	console.execute("stars 2")
	_check(_wanted.stars == 2, "el truco de estrellas fija el nivel")
	# Sin persecución las rebanadas 4 y 5 corren con el jugador vivo y sin disparos.
	_isolate_player()
	console.execute("gravity")
	console.execute("gravity")
## Corta la búsqueda y aparta a la policía para que no mate al jugador ni le cobre gastos médicos durante la prueba del taller.
func _isolate_player() -> void:
	_wanted.clear_wanted()
	var witness = _district.get_node_or_null("WitnessSystem")
	if witness != null: witness.cancel()
	var spawner = _district.get_node_or_null("PoliceSpawner")
	if spawner != null: spawner.set_physics_process(false)
	for node in get_nodes_in_group("police") + get_nodes_in_group("police_officers"):
		# Las patrullas del spawner son un conjunto fijo: se guardan, no se liberan.
		if node is VehicleBody3D and node.get_parent() == spawner: spawner._rest(node)
		else: node.queue_free()
	var player = get_first_node_in_group("player")
	if player != null and player.is_dead():
		player.revive()
		player.visible = true
		player.set_collision_enabled(true)
		_signals.is_player_dead = false
func _finish() -> void:
	for slice in _slices: if is_instance_valid(slice): slice.free()
	_slices.clear()
	print("")
	if _checks != EXPECTED_CHECKS:
		_fails.append("se esperaban %d comprobaciones y se hicieron %d (corte temprano en alguna etapa)" % [EXPECTED_CHECKS, _checks])
	if _fails.is_empty():
		print("RESULTADO: %d comprobaciones, todas correctas." % _checks)
		quit(0)
	else:
		print("RESULTADO: %d comprobaciones, %d fallos." % [_checks, _fails.size()])
		for f in _fails:
			print("  - ", f)
		quit(1)
