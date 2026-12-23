extends Node
## Rebanada 7: puerto, tren elevado, túnel, comercios, carrera nocturna, clima,
## parkour, frenesí y récords. Los módulos viven bajo Slice7World del distrito.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
var _tree: SceneTree = null; var _check: Callable = Callable()
var _signals: Node = null; var _money: Node = null; var _wanted: Node = null
var _player = null; var _world = null; var _hub = null
var _district = null
var _harbor = null; var _train = null; var _tunnel = null
var _store = null; var _safehouse = null; var _economy = null
var _race = null; var _weather = null; var _mayhem = null
var _records = null; var _parkour = null
var _steps: Array = []; var _step := 0; var _wait := 0.0
var _cars: Array = []; var _water_car = null; var _train_car = null
var _race_car = null; var _slide_car = null
var _driven_car = null
var _money_before := 0; var _days_before := 0.0; var _stars_before := 0
func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree; _check = check_cb
	_district = district
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_money = tree.root.get_node_or_null("GlobalMoney")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_records = tree.root.get_node_or_null("RecordsManager")
	_player = tree.get_first_node_in_group("player")
	_world = district.get_node_or_null("Slice7World")
	if _world != null:
		_harbor = _world.get_node_or_null("HarborWater")
		_train = _world.get_node_or_null("ElevatedTrain")
		_tunnel = _world.get_node_or_null("Tunnel")
		_store = _world.get_node_or_null("GunStore")
		_safehouse = _world.get_node_or_null("Safehouse")
		_economy = _world.get_node_or_null("StreetEconomy")
		_race = _world.get_node_or_null("StreetRace")
		_weather = _world.get_node_or_null("WeatherSystem")
		_mayhem = _world.get_node_or_null("MayhemMode")
		_hub = _world.get_node_or_null("InteractHub")
	_parkour = _player.get_node_or_null("Parkour") if _player != null else null
	_calm_police()
	if _player != null:
		_player.active = true; _player.visible = true; _player.set_collision_enabled(true)
		_player.global_position = Vector3(0.0, 1.0, 0.0)
	_steps = [
		[_presence, 0.1], [_harbor_enter, 4.2], [_harbor_sunk, 0.1],
		[_harbor_swim, 0.15], [_harbor_dock, 0.2],
		[_harbor_driver_sink, 0.1], [_harbor_driver_eject, 0.0],
		[_train_board, 0.15],
		[_train_ride, 0.1], [_tunnel_enter, 0.2], [_tunnel_exit, 0.15],
		[_store_buy, 0.0], [_safehouse_enter, 0.1], [_safehouse_car, 0.1],
		[_economy_buy, 0.0], [_race_start, 0.2], [_race_finish, 0.0],
		[_weather_storm, 0.25], [_weather_clear, 0.1], [_parkour_climb, 0.15],
		[_parkour_slide, 0.15], [_mayhem_run, 0.1], [_records_check, 0.0],
		[_cleanup, 0.05],
	]
func finished() -> bool:
	return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0
func advance(delta: float) -> void:
	if _check.is_null():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		(step[0] as Callable).call()
		_wait = step[1]
		if _wait > 0.0:
			return
func _calm_police() -> void:
	_wanted.clear_wanted()
	for node in _tree.get_nodes_in_group("police") + _tree.get_nodes_in_group("police_officers"):
		node.queue_free()
	var spawner = _world.get_parent().get_node_or_null("PoliceSpawner") if _world != null else null
	if spawner != null: spawner.set_process(false)
func _make_car(kind: String, position3: Vector3):
	var car = load(FACTORY).create(kind)
	_tree.root.add_child(car)
	car.global_position = position3
	_cars.append(car)
	return car
func _presence() -> void:
	print("[30] Módulos de la Rebanada 7 presentes")
	_check.call(_world != null, "el distrito monta los módulos de la Rebanada 7")
	for module in [_harbor, _train, _tunnel, _store, _safehouse, _economy,
			_race, _weather, _mayhem, _hub, _records, _parkour]:
		_check.call(module != null, "módulo presente (%s)" % str(module))
	_check.call(_harbor.water_bounds().size.x >= 100.0, "el puerto abre una dársena amplia")
	_check.call(_train.train_cycle_seconds() == 45.0, "un tren cruza el distrito cada 45 s")
	_check.call(_tunnel.is_inside(Vector3(0.0, -7.0, 0.0)), "el túnel cruza bajo la avenida")
	_check.call(_store.prices().size() == 6, "la armería tiene seis puestos")
	_check.call(_safehouse.hours_advanced() == 6.0, "el piso franco adelanta 6 horas")
	_check.call(_economy.prices()["hotdog"] == 13, "el perrito caliente cuesta $13 en el centro")
	_check.call(_weather.friction_multiplier() == 0.75, "la tormenta deja el asfalto al 75 %")
	_check.call(_mayhem.time_left() == 0.0, "el frenesí espera apagado")
	_check.call(_records.path().ends_with(".json"), "los récords se guardan en JSON")
func _harbor_enter() -> void:
	print("[31] Puerto: flotación de 4 s y hundimiento")
	_water_car = _make_car("sedan", Vector3(360.0, -0.2, 0.0))
	_player.global_position = Vector3(360.0, -0.6, 0.0)
	_check.call(_harbor.is_in_water(_water_car), "el coche entra en la dársena")
	_check.call(_harbor.floating_time(_water_car) == 0.0, "el coche flota al tocar el agua")
func _harbor_sunk() -> void:
	_check.call(_harbor.is_sunk(_water_car), "pasados 4 s el coche se hunde")
	_check.call(_harbor.sunk_count() >= 1, "el puerto contabiliza el hundimiento")
func _harbor_swim() -> void:
	_check.call(_harbor.is_player_swimming(), "el jugador nada al caer al agua")
	_check.call(_player.is_swimming(), "el controlador cambia al modo natación")
func _harbor_dock() -> void:
	_check.call(_harbor.return_to_dock(_player), "las escaleras devuelven al jugador a tierra")
	_check.call(_player.global_position.distance_to(_harbor.swim_exit_position()) < 3.0,
		"el jugador sale por el muelle")
	_check.call(not _player.is_swimming(), "al pisar tierra se acaba la natación")
## [31c] Softlock del puerto (WORLD-4): si el coche conducido se hunde del
## todo, el jugador debe quedar expulsado, visible y con colisión, no
## encerrado en un RigidBody3D que está a punto de liberarse.
func _harbor_driver_sink() -> void:
	print("[31c] Puerto: hundir el coche conducido no deja al jugador encerrado")
	_driven_car = _make_car("sedan", Vector3(360.0, -0.2, 10.0))
	_district.call("_enter_vehicle", _driven_car)
	# Salta directo a "a punto de borrarse" para no esperar los 4 s de
	# flotación + 10 s de hundimiento en tiempo real.
	_harbor._vehicles[_driven_car.get_instance_id()] = \
		{"t": _harbor.FLOAT_DURATION, "sunk": _harbor.SINK_LIFETIME - 0.02}
func _harbor_driver_eject() -> void:
	_check.call(not is_instance_valid(_driven_car) and _player.visible and _player.collision_layer != 0,
		"hundir el coche conducido expulsa al jugador, visible y con colisión (softlock WORLD-4)")
func _train_board() -> void:
	print("[32] Tren elevado: vagones transitables")
	_train_car = _train.spawn_train_now()
	_check.call(_train.train_present() and _train_car != null, "el tren entra en la vía elevada")
	var wagon = _train_car.get_child(0) if _train_car.get_child_count() > 0 else _train_car
	_player.global_position = wagon.global_position + Vector3(0.0, 1.5, 0.0)
	_check.call(_train.board(_player), "el jugador sube al techo del vagón")
	_check.call(_train.is_on_roof(_player), "el techo sostiene al jugador")
	_check.call(absf(_player.global_position.y - _train.ride_y()) < 2.0,
		"el jugador viaja a la altura del techo (%.1f)" % _player.global_position.y)
func _train_ride() -> void:
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	_check.call(_train.station_count() == 2, "el tren enlaza dos estaciones")
func _tunnel_enter() -> void:
	print("[33] Túnel subterráneo con eco")
	_player.global_position = Vector3(0.0, -7.0, 0.0)
	_check.call(_tunnel.tunnel_bounds().size.z >= 400.0, "el túnel cruza el distrito entero")
func _tunnel_exit() -> void:
	_check.call(_tunnel.reverb_active(), "dentro del túnel el motor y los tiros tienen eco")
	_check.call(_tunnel.effect_index() >= 0 and _tunnel.effect_valid(), "el efecto de reverb vive en el bus Master")
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	_check.call(not _tunnel.is_inside(_player.global_position), "la avenida queda fuera del túnel")
func _store_buy() -> void:
	print("[34] Armería clandestina")
	_money.add(2000); _player.armor = 0.0
	_money_before = _money.money
	var armor_msg: String = _store.buy("armor", _player)
	_check.call(armor_msg.contains("Chaleco") and _player.armor >= 100.0,
		"el chaleco de $200 llega al 100 %")
	_check.call(_money.money == _money_before - 200, "la armería cobra el precio exacto")
	_money_before = _money.money
	var rifle_msg: String = _store.buy("sniper", _player)
	_check.call(rifle_msg.contains("rancotirador"), "el rifle de francotirador se compra")
	_check.call(_money.money == _money_before - 900, "el rifle cuesta $900")
	_check.call(_store.prices()["sniper"] == 900, "el escaparate anuncia los precios")
func _safehouse_enter() -> void:
	print("[35] Piso franco: salud, descanso y estrellas")
	_player.health = 40.0
	_wanted.set_stars(0)  # con búsqueda activa el piso no abre (regla de seguridad)
	_days_before = _tree.root.get_node("DayNight").time_of_day
	var msg: String = _safehouse.enter(_player)
	_check.call(is_equal_approx(_days_before, _tree.root.get_node("DayNight").time_of_day), "entrar no adelanta el ciclo")
	_check.call(_player.health >= 99.0, "el piso franco restaura la salud al 100 %")
	_check.call(_wanted.stars == 0 and msg.contains("Piso franco"), "el piso franco limpia las estrellas y resume la estancia")
	_safehouse.get_node("Bed").rest(_player)
	_check.call(is_equal_approx(fmod(_days_before + 120.0, 480.0),
		_tree.root.get_node("DayNight").time_of_day), "la cama adelanta 6 horas")
func _safehouse_car() -> void:
	var car = _make_car("sedan", _safehouse.garage_position())
	car.add_to_group("player_vehicle")
	_safehouse.enter(_player)
	_check.call(_safehouse.stored_vehicle() == car, "el garaje guarda el vehículo")
	_check.call(car.freeze, "el coche guardado queda congelado")
	_check.call(not car.is_in_group("player_vehicle"), "el coche deja de estar en uso")
	_check.call(_safehouse.release_vehicle() == car, "el garaje devuelve el coche")
	_check.call(not car.freeze, "al salir el coche vuelve a rodar")
func _economy_buy() -> void:
	print("[36] Economía callejera: perritos y cajeros")
	_player.health = 50.0; _money.add(100)
	_money_before = _money.money
	_check.call(_economy.buy_hotdog(_player), "el carrito vende un perrito por $13")
	_check.call(_player.health >= 74.0, "el perrito cura un 25 % de salud")
	_check.call(_money.money == _money_before - 13, "el carrito cobra $13")
	_stars_before = _wanted.stars
	_check.call(_economy.smash(_economy.atms()[0]), "el cajero se puede reventar")
	_check.call(_wanted.stars == mini(6, _stars_before + 2), "reventar el cajero suma 2 estrellas")
	_check.call(_economy.spawned_bills() > 0, "el cajero escupe billetes")
	_wanted.set_stars(0)
func _race_start() -> void:
	print("[37] Carrera nocturna de neón")
	_race.set_night_override(true); _money.add(1000)
	_race_car = _make_car("sports", _race.start_position() + Vector3(0.0, 1.0, 2.0))
	_race_car.add_to_group("player_vehicle")
	_player.global_position = _race.start_position()
	var msg: String = _race.start_race(_player, 100)
	_check.call(msg.contains("Carrera"), "la carrera arranca con apuesta (%s)" % msg)
	_check.call(_race.is_active(), "la carrera queda en marcha")
	_check.call(_race.racer_count() == 3, "tres deportivos rivales toman la salida")
	_check.call(_race.track_points().size() == 5, "el circuito rodea la manzana")
func _race_finish() -> void:
	# Dos giros en U junto a la meta ya no regalan una vuelta.
	_check.call(not _race.track_player_lap(_player),
		"sin cruzar los checkpoints la meta no paga premio")
	for _lap in 2:
		for corner in _race.track_points().slice(1):
			_race_car.global_position = corner
			_race._update_player_tracking()
		_race_car.global_position = _race.start_position()
		_race._update_player_tracking()
	_check.call(_race.player_laps() == 2, "el jugador completa las 2 vueltas")
	_check.call(_race.payout() == 200, "el ganador cobra el doble de la apuesta")
	_check.call(not _race.is_active(), "la carrera se cierra al terminar")
	_check.call(_race.finish_race(true).contains("ganado"), "el mensaje paga la apuesta")
	_race_car.remove_from_group("player_vehicle")
func _weather_storm() -> void:
	print("[38] Tormenta: lluvia, brillo y menos agarre")
	_weather.set_storm(true)
	_check.call(_weather.is_storming(), "la tormenta descarga sobre el distrito")
	_check.call(_weather.affected_wheels() >= 4,
		"las ruedas del tráfico pierden agarre (%d)" % _weather.affected_wheels())
	_check.call(_weather.wet_asphalt_visible(), "el asfalto se vuelve brillante")
	_check.call(_weather.rain_visible(), "la lluvia cae alrededor del jugador")
	_check.call(_weather.peds_sheltering() > 0, "los peatones corren a cubrirse")
func _weather_clear() -> void:
	_weather.set_storm(false)
	_check.call(not _weather.is_storming(), "la tormenta amaina")
	_check.call(not _weather.wet_asphalt_visible(), "el asfalto vuelve a su acabado seco")
	_check.call(_weather.affected_wheels() == 0, "las ruedas recuperan el agarre")
func _parkour_climb() -> void:
	print("[39] Parkour: bardas, cofres y escaleras de incendio")
	_check.call(_parkour != null, "el jugador lleva el módulo de parkour")
	_player.global_position = Vector3(41.1, 1.1, 8.0)
	_player.rotation.y = PI * 0.5
	_check.call(_parkour.try_climb(), "el jugador trepa la fachada de una manzana")
	_check.call(_player.velocity.y > 0.0, "la trepa impulsa hacia arriba")
	_check.call(_parkour.ladders().size() == 2, "hay dos escaleras de incendio")
	_check.call(_parkour.roof_position(0).y >= 12.0, "la escalera alcanza la azotea")
	_slide_car = _make_car("sedan", Vector3(12.0, 0.55, 25.0))
	_slide_car.freeze = true
func _parkour_slide() -> void:
	_player.global_position = Vector3(12.0, 0.6, 22.0)
	_player.rotation.y = PI
	_player.velocity = Vector3(0.0, 0.0, 6.0)
	_check.call(_parkour.try_slide(), "el jugador se desliza sobre el cofre de un coche")
	_check.call(_parkour.last_slide_vehicle() == _slide_car, "el deslizamiento detecta el coche")
	_player.global_position = _parkour.ladder_base(1) + Vector3(0.0, 0.0, 1.5)
	_check.call(_parkour.climb_fire_escape(_player), "la escalera de incendio sube a la azotea")
	_check.call(_parkour.is_on_roof(_player), "el jugador queda sobre la azotea")
func _mayhem_run() -> void:
	print("[40] Frenesí: lanzacohetes y munición infinita")
	_player.global_position = _mayhem.icon_position() + Vector3(0.0, -1.2, 0.0)
	var msg: String = _mayhem.collect(_player)
	_check.call(msg.contains("FRENESÍ"), "recoger el icono arranca el frenesí")
	_check.call(_mayhem.is_active(), "el modo queda activo")
	_check.call(_mayhem.rocket_equipped(), "el lanzacohetes sustituye al arma")
	_check.call(_mayhem.time_left() > 80.0, "el frenesí dura 90 s")
	var victim = _make_car("sedan", Vector3(0.0, 1.0, 10.0))
	victim.set_meta("player_caused", true)  # el frenesí solo paga coches del jugador
	_signals.emit_vehicle_destroyed(victim)
	_check.call(_mayhem.score() >= 3, "destruir coches suma puntos de daño")
	_check.call(_mayhem.money_earned() >= 150, "el daño del frenesí paga en efectivo")
	_mayhem.end_mayhem()
	_check.call(not _mayhem.is_active(), "al terminar vuelve el arma normal")
func _records_check() -> void:
	print("[41] Récords persistentes")
	var original: String = _records.path()
	_records.set_path("user://liberty_records_test.json")
	_records.reset()
	_check.call(_records.submit("cars_destroyed", 7.0), "un récord nuevo se acepta")
	_check.call(not _records.submit("cars_destroyed", 3.0), "una marca peor no sustituye")
	_check.call(_records.best("cars_destroyed") == 7.0, "el récord se consulta")
	_check.call(_records.save(), "los récords se escriben en disco")
	_check.call(FileAccess.file_exists("user://liberty_records_test.json"), "el JSON existe")
	_records.reset(); _records.load_records()
	_check.call(_records.best("cars_destroyed") == 0.0, "reset borra la marca")
	_check.call(_records.summary().contains("Récords"), "la consola resume los récords")
	_records.reset(); _records.set_path(original)
func _cleanup() -> void:
	if _weather != null: _weather.set_storm(false)
	if _mayhem != null: _mayhem.end_mayhem()
	if _wanted != null: _wanted.set_stars(0)
	if _signals != null:
		_signals.k9_enabled = false; _signals.melee_mode = false
	if _player != null:
		_player.global_position = Vector3(0.0, 1.0, 0.0)
		_player.velocity = Vector3.ZERO; _player.swimming = false
		if _player.is_dead():
			_player.revive(); _player.visible = true; _player.set_collision_enabled(true)
	for node in _cars:
		if node != null and is_instance_valid(node): node.free()
	Engine.time_scale = 1.0
