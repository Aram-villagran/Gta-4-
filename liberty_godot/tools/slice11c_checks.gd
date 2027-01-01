extends Node
## Rebanada 11c (Fase 4D): la escultura final que se juega. Cuatro locales
## entrables con su marca en el radar, perchero de vestuario, y los arreglos
## pedidos: la búsqueda se borra al morir, el daño avisa en pantalla y la
## policía solo reacciona a lo que hizo el jugador.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const LOCALES := [
	["Store247", "store_247"],
	["ModGarage", "mod_garage"],
	["LibertyDiner", "liberty_diner"],
	["PawnShop", "pawn_shop"],
]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _player = null
var _world = null
var _money: Node = null
var _wanted: Node = null
var _signals: Node = null
var _started := false
var _done := false

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player")
	_world = district.get_node_or_null("Slice7World")
	_money = tree.root.get_node_or_null("GlobalMoney")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_signals = tree.root.get_node_or_null("GlobalSignals")
func finished() -> bool:
	return _done
func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()
func _run() -> void:
	await _locals()
	await _store_rob()
	await _pawn_trade()
	await _garage_upgrade()
	await _diner_meal()
	await _wardrobe_styles()
	_markers()
	await _death_clears_wanted()
	_ghost_crimes()
	_damage_feedback()
	_done = true
## [108] Los cuatro locales entran y salen con la E, con el jugador teletransportado.
func _locals() -> void:
	print("[108] 4D: locales entrables")
	for spec in LOCALES:
		var local: Node = _world.get_node_or_null(spec[0]) if _world != null else null
		_check.call(local != null, "el local %s existe en el distrito" % spec[0])
		if local == null:
			continue
		_check.call(local.is_in_group("interactables") \
			and local.is_in_group(String(spec[1])),
			"%s está enchufado al hub de interacción" % spec[0])
		var door: Vector3 = local.call("door_position") + Vector3(0.0, 1.0, 0.0)
		_player.global_position = door
		_check.call(String(local.call("get_prompt", _player)).length() > 0,
			"junto a la puerta, %s invita a entrar" % spec[0])
		_player.global_position = door + Vector3(0.0, 0.0, 9.0)
		_check.call(String(local.call("get_prompt", _player)) == "",
			"a 9 m, %s ya no ofrece la puerta" % spec[0])
		_player.global_position = door
		local.call("interact", _player)
		_check.call(bool(local.call("inside")) and _player.global_position.y < -100.0,
			"entrar en %s lleva al interior bajo tierra" % spec[0])
		_check.call((local.call("interior") as Node3D).visible,
			"el interior de %s se enciende al entrar" % spec[0])
		if spec[0] == "PawnShop":  # la entrada queda a la misma distancia del chaleco que de la salida
			_player.global_position = local._interior.to_global(local.STATIONS["exit"] + Vector3.UP)
		local.call("interact", _player)
		_check.call(not bool(local.call("inside")) and _player.global_position.distance_to(door) < 4.0,
			"salir de %s devuelve al jugador a la calle" % spec[0])
		await _wait(1)

## [109] La caja del 24/7 suelta dinero una vez por visita y sube 2 estrellas.
func _store_rob() -> void:
	print("[109] 4D: robo de la caja del 24/7")
	var store: Node = _world.get_node_or_null("Store247") if _world != null else null
	if store == null or _money == null:
		return
	_player.global_position = store.call("door_position") + Vector3(0.0, 1.0, 0.0)
	store.call("interact", _player)
	var before := int(_money.get("money"))
	_wanted.call("clear_wanted")
	var haul := int(store.call("rob", _player))
	_check.call(haul > 0 and int(_money.get("money")) == before + haul,
		"la caja paga $%d y el dinero llega al bolsillo" % haul)
	_check.call(int(_wanted.call("get_stars")) >= 2,
		"vaciar la caja pone a la policía tras el jugador")
	_check.call(int(store.call("rob", _player)) == 0 \
		and int(store.call("shelves")) == 4 \
		and bool(store.call("smash_shelf", 0)) \
		and not bool(store.call("smash_shelf", 0)),
		"el robo es único por visita y las cuatro estanterías se rompen una vez")
	_check.call(String(store.call("buy_snack", _player)).length() > 0,
		"la nevera vende algo comestible")
	store.call("interact", _player)
	_wanted.call("clear_wanted")
	await _wait(1)

## [110] El empeño paga la chatarra y vende munición. Nunca cobra de más.
func _pawn_trade() -> void:
	print("[110] 4D: compraventa en la casa de empeño")
	var pawn: Node = _world.get_node_or_null("PawnShop") if _world != null else null
	if pawn == null or _money == null:
		return
	_player.set_meta("liberty_scrap", 0)
	var before := int(_money.get("money"))
	_check.call(int(pawn.call("add_scrap", _player, 2)) == 2 \
		and String(pawn.call("sell_scrap", _player)).begins_with("Vendido") \
		and int(_money.get("money")) == before + int(pawn.call("price_of", pawn.SCRAP_PRICE)) \
		and int(_player.get_meta("liberty_scrap", 0)) == 1,
		"vender una pieza paga la tarifa del barrio y descuenta una")
	_player.set_meta("liberty_scrap", 0)
	_check.call(String(pawn.call("sell_scrap", _player)) == "No llevas nada que vender",
		"sin chatarra, la casa de empeño no paga nada")
	_money.call("add", 200)
	var before_ammo := int(_money.get("money"))
	_player.global_position = pawn.call("door_position") + Vector3(0.0, 1.0, 0.0)
	pawn.call("interact", _player)
	pawn.call("buy_ammo", _player)
	var charge := before_ammo - int(_money.get("money"))
	pawn.call("buy_ammo", _player)
	var after_ammo := int(_money.get("money"))
	_check.call(charge > 0 and before_ammo - charge - after_ammo == charge and after_ammo >= 0,
		"la munición se cobra una sola vez y sin dejar saldo negativo")
	pawn.call("interact", _player)
	_money.call("spend", 200)
	await _wait(1)

## [111] El taller mejora el coche que el jugador tiene al lado.
func _garage_upgrade() -> void:
	print("[111] 4D: mejoras del taller clandestino")
	var garage: Node = _world.get_node_or_null("ModGarage") if _world != null else null
	if garage == null or _money == null:
		return
	var car: VehicleBody3D = load(FACTORY).create("sedan")
	_district.add_child(car)
	car.global_position = Vector3(760.0, 1.0, 760.0)
	car.add_to_group("player_vehicle")
	car.set_physics_process(false)
	_money.call("add", 400)
	var before := int(_money.get("money"))
	var fee := int(garage.call("price"))
	var message := String(garage.call("apply_upgrade", "motor", _player))
	_check.call(message.length() > 0 and int(_money.get("money")) == before - fee,
		"la mejora de motor cobra lo que anuncia el taller ($%d)" % fee)
	var applied: Dictionary = garage.call("upgrades")
	_check.call(applied.has("motor"), "el taller recuerda la mejora del coche")
	var again := String(garage.call("apply_upgrade", "motor", _player))
	_check.call(int(_money.get("money")) == before - fee,
		"repetir la mejora no vuelve a cobrar (%s)" % again)
	car.remove_from_group("player_vehicle")
	car.free()
	_money.call("spend", 200)
	await _wait(1)

## [112] El menú del diner cura y deja un alivio temporal contra el daño.
func _diner_meal() -> void:
	print("[112] 4D: menú completo del Liberty Diner")
	var diner: Node = _world.get_node_or_null("LibertyDiner") if _world != null else null
	if diner == null or _money == null:
		return
	_money.call("add", 100)
	_player.global_position = diner.call("door_position") + Vector3(0.0, 1.0, 0.0)
	diner.call("interact", _player)
	_check.call(bool(diner.call("inside")), "el diner deja entrar al cliente")
	var room := diner.call("interior") as Node3D
	_player.global_position = room.global_position + Vector3(-2.0, 1.0, -2.8)
	var before := int(_money.get("money"))
	var message := String(diner.call("interact", _player))
	_check.call(int(_money.get("money")) == before - 25,
		"el menú completo cobra $25 (%s)" % message)
	_check.call(float(diner.call("buff_remaining")) > 55.0,
		"la comida deja unos 60 s de resistencia al daño")
	_player.global_position = room.global_position + Vector3(0.0, 1.0, 4.8)
	diner.call("interact", _player)
	await _wait(1)
## [113] El perchero cambia el aspecto y el cambio llega a las mallas del rig.
func _wardrobe_styles() -> void:
	print("[113] 4D: vestuario personalizable")
	var wardrobe: Node = _world.get_node_or_null("Wardrobe") if _world != null else null
	_check.call(wardrobe != null, "el perchero existe en el piso franco")
	if wardrobe == null:
		return
	_player.global_position = wardrobe.global_position + Vector3(0.0, 1.0, 0.0)
	var applied := String(wardrobe.call("interact", _player))
	var custom: Node = _player.get_node_or_null("PlayerCustomization")
	_check.call(custom != null, "el perchero monta la personalización del jugador")
	if custom == null:
		return
	var state: Dictionary = custom.call("current")
	_check.call(String(state.get("nombre", "")) != "" and state.has("piel") \
		and state.has("pelo") and state.has("ropa"),
		"el aspecto tiene preset y tres tonos (%s)" % applied)
	_check.call(int(custom.call("preset_count")) >= 4,
		"hay %d presets de aspecto" % int(custom.call("preset_count")))
	var body: MeshInstance3D = _find_body_mesh()
	_check.call(body != null and body.material_override is StandardMaterial3D,
		"el cuerpo del rig recibe su material propio")
	var piel_antes: Color = custom.call("current")["piel"]
	custom.call("next_style", "piel")
	_check.call(Color(custom.call("current")["piel"]) != piel_antes,
		"también se puede cambiar solo el tono de piel")
	var ropa_antes: Color = custom.call("current")["ropa"]
	custom.call("next_style", "camiseta")
	_check.call(Color(custom.call("current")["ropa"]) != ropa_antes,
		"el alias camiseta cae en el tono de ropa")
	await _wait(1)
## [114] Cada local deja su punto de color en el grupo que dibuja el radar.
func _markers() -> void:
	print("[114] 4D: marcas de los locales en el minimapa")
	var marked: Array = _tree.get_nodes_in_group("map_markers")
	var found := 0
	for spec in LOCALES:
		for node in marked:
			if node.name == String(spec[0]) and node.get_meta("map_color", null) is Color:
				found += 1
	_check.call(found == LOCALES.size(),
		"los cuatro locales aparecen en el radar con su color (%d)" % found)
## [115] Morir borra la búsqueda. Un crimen posterior la vuelve a subir.
func _death_clears_wanted() -> void:
	print("[115] 4D: la búsqueda se borra al morir")
	if _wanted == null or _signals == null:
		return
	_wanted.call("set_stars", 4)
	_signals.set("is_player_dead", true)
	await _wait(3)
	_check.call(int(_wanted.call("get_stars")) == 0,
		"con el jugador muerto no queda búsqueda")
	_wanted.call("add_crime", "civilian_killed")
	_check.call(int(_wanted.call("get_stars")) == 0,
		"un testigo tardío no reabre el caso en el cadáver")
	_signals.set("is_player_dead", false)
	_wanted.call("add_crime", "civilian_killed")
	_check.call(int(_wanted.call("get_stars")) > 0,
		"al revivir, un crimen vuelve a poner estrellas")
	_wanted.call("clear_wanted")
	await _wait(1)
## [116] Un accidente del tráfico o una explosión ajena no levantan la búsqueda.
func _ghost_crimes() -> void:
	print("[116] 4D: la policía no se inventa crímenes")
	var witness: Node = _district.find_child("WitnessSystem", true, false)
	_check.call(witness != null, "el distrito monta el sistema de testigos")
	if witness == null or _wanted == null:
		return
	_wanted.call("clear_wanted")
	var wreck := Node3D.new()
	_district.add_child(wreck)
	witness.call("_on_vehicle_destroyed", wreck)
	_check.call(not bool(witness.call("is_calling")) \
		and int(_wanted.call("get_stars")) == 0,
		"un coche calcinado por el tráfico no genera denuncia")
	witness.call("_on_civilian_killed", wreck)
	_check.call(int(_wanted.call("get_stars")) == 0,
		"un cadáver sin autor conocido no sube estrellas")
	_wanted.call("clear_wanted")
	wreck.free()
## [117] Un golpe pinta la pantalla y el arco apunta hacia quien disparó.
func _damage_feedback() -> void:
	print("[117] 4D: aviso de daño en pantalla")
	var feedback: Node = _tree.root.find_child("DamageFeedback", true, false)
	_check.call(feedback != null, "el HUD monta la capa de daño")
	if feedback == null:
		return
	_check.call(_signals != null and _signals.has_signal("player_damaged") \
		and bool(feedback.get("_signal_hooked")),
		"el aviso escucha la señal global de daño")
	feedback.call("show_damage", 40.0, Vector3(1.0, 0.0, 0.0))
	var strong := float(feedback.get("_flash"))
	_check.call(strong >= 0.99, "un golpe fuerte pinta el borde entero (%.2f)" % strong)
	await _wait(45)
	_check.call(float(feedback.get("_flash")) < strong * 0.2,
		"el destello se apaga en medio segundo")
	feedback.call("show_damage", 10.0, Vector3(0.0, 0.0, -1.0))
	var soft := float(feedback.get("_flash"))
	_check.call(soft > 0.0 and soft < strong * 0.5,
		"un roce pinta menos que un disparo (%.2f)" % soft)
	await _wait(45)

## La malla del cuerpo es la primera con material del rig de Quaternius.
func _find_body_mesh() -> MeshInstance3D:
	for mesh in _player.get_node("Visual").find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).material_override is StandardMaterial3D:
			return mesh as MeshInstance3D
	return null

func _wait(frames: int) -> void:
	# Los autoloads limpian en `_process`: la física puede repetirse sin él.
	for _i in frames:
		await _tree.process_frame
