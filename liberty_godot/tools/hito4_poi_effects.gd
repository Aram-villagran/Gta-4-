extends RefCounted
## Uso real de cada tipo de local exterior, por el mismo hub que atiende la E. Lo
## recorre hito4_poi_checks.gd (`suite`), con el jugador ya apartado y los locales
## sueltos entre un paso y el siguiente: así se ve lo que recuerdan al volver.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const DispatchResponseSolver := preload("res://scripts/police/dispatch_response_solver.gd")
const EYES := Vector3(0.0, 0.95, 0.0)
const SCRAP := &"liberty_scrap"

var _suite: Node = null
var _check: Callable = Callable()
var _player: CharacterBody3D = null
var _money: Node = null
var _wanted: Node = null
var _economy: Node = null
var _car: VehicleBody3D = null


func _init(suite: Node, check_cb: Callable, tree: SceneTree, world: Node, car: VehicleBody3D) -> void:
	_suite = suite
	_check = check_cb
	_player = tree.get_first_node_in_group(&"player") as CharacterBody3D
	_money = tree.root.get_node(^"GlobalMoney")
	_wanted = tree.root.get_node(^"WantedManager")
	_economy = world.get_node(^"StreetEconomy")
	_car = car


func steps() -> Array[Callable]:
	return [_dedupe, _store, _store_memory, _store_refill, _garage, _pawn, _pawn_memory, _safehouse, _spray,
		_cart, _atm, _atm_memory]


## Monta el local y lleva al jugador a su puerta con la E ya pulsada.
func _enter(kind: String) -> Node3D:
	var node: Node3D = _suite.call("mount", kind)
	_press(_suite.call("front", kind, node))
	return node


func _press(spot: Vector3) -> String:
	_suite.call("prompt_at", spot)
	return _suite.call("press_e")


## Precio que lleva escrito un aviso del local: las tarifas cambian con el barrio.
func _price(text: String) -> int:
	return text.get_slice("$", 1).to_int() if text.contains("$") else -1


func _inside(node: Node3D) -> bool:
	return node.call("inside") and _player.global_position.y < -100.0


## Con un local ya en su sitio, el exterior que lo repetiría no se monta.
func _dedupe() -> void:
	var spawner: Node = _suite.get("spawner")
	var all: Array[Dictionary] = spawner.get("_entries")
	var world := Node3D.new()
	var twin := Node3D.new()
	twin.position = all[0]["position"] + Vector3(3.0, 0.0, 0.0)
	world.add_child(twin)
	var other: Node3D = (spawner.get_script() as GDScript).new()
	world.add_child(other)
	_suite.add_child(world)
	var left: Array[Dictionary] = other.get("_entries")
	_check.call(left.size() == all.size() - 1 and left[0]["block"] != all[0]["block"],
		"hito 4c: un sitio ya ocupado por un local no se monta dos veces")
	world.free()


func _store() -> void:
	_money.set("money", 0)
	var store := _enter("Store247")
	var entered := _inside(store)
	var room := (store.call("interior") as Node3D).global_position
	var register: Vector3 = room + store.get("REGISTER_OFFSET") + EYES
	var offer: String = _suite.call("prompt_at", register)
	_press(register)
	_check.call(entered and offer.contains("caja") and int(_money.get("money")) >= 250 \
		and int(_wanted.call("get_stars")) == 2,
		"hito 4c: el 24/7 exterior deja entrar y vaciar la caja (+$%d y 2 estrellas)" % _money.get("money"))
	_suite.get("spawner").call("_on_timer")
	_check.call(not store.is_queued_for_deletion() and _inside(store),
		"hito 4c: el local no se suelta con el jugador en su interior")
	_press(room + store.get("ENTRY_OFFSET"))
	_check.call(not store.call("inside") and _player.global_position.is_equal_approx(_suite.call("front", "Store247", store)),
		"hito 4c: salir del 24/7 exterior devuelve a su puerta")


func _store_memory() -> void:
	var store := _enter("Store247")
	var room := (store.call("interior") as Node3D).global_position
	var offer: String = _suite.call("prompt_at", room + store.get("REGISTER_OFFSET") + EYES)
	_check.call(_inside(store) and not offer.contains("caja") and float(store.call("rob_cooldown_remaining")) > 30.0,
		"hito 4c: alejarse y volver no rellena la caja del 24/7")


## El reloj de la caja sigue con el local suelto, como el del 24/7 del núcleo.
func _store_refill() -> void:
	var spawner: Node = _suite.get("spawner")
	for _i in ceili(61.0 / float(spawner.get("REFRESH_SEC"))):
		spawner.call("_on_timer")
	var store := _enter("Store247")
	var room := (store.call("interior") as Node3D).global_position
	var offer: String = _suite.call("prompt_at", room + store.get("REGISTER_OFFSET") + EYES)
	_check.call(offer.contains("caja"), "hito 4c: la caja del 24/7 se repone en 60 s aunque el jugador esté lejos")


func _garage() -> void:
	var garage := _enter("ModGarage")
	var entered := _inside(garage)
	_press(_player.global_position)
	_check.call(entered and not garage.call("inside") and _player.global_position.y > -10.0,
		"hito 4c: el taller clandestino exterior deja entrar y salir")
	_money.set("money", 1000)
	_car.add_to_group(&"player_vehicle")
	var price := _price(garage.call("apply_upgrade", "motor", _player))
	var paid := 1000 - int(_money.get("money"))
	var again: String = (_suite.call("mount", "ModGarage", 1) as Node3D).call("apply_upgrade", "motor", _player)
	_car.remove_from_group(&"player_vehicle")
	_check.call(price > 0 and paid == price and int(_money.get("money")) == 1000 - price,
		"hito 4c: una mejora no se apila yendo a otro taller (%s)" % again)


func _pawn() -> void:
	_money.set("money", 1000)
	_player.set("armor", 0.0)
	_player.remove_meta(SCRAP)
	var shop := _enter("PawnShop")
	var entered := _inside(shop)
	var room := (shop.call("interior") as Node3D).global_position + EYES
	var stations: Dictionary = shop.get("STATIONS")
	var vest := _price(_suite.call("prompt_at", room + stations["vest"]))
	_suite.call("press_e")
	_check.call(entered and float(_player.get("armor")) == 100.0 and vest > 0 and int(_money.get("money")) == 1000 - vest,
		"hito 4c: la casa de empeño exterior vende el chaleco al precio de su aviso ($%d)" % vest)
	_press(room + stations["scrap"])
	var scrap := _price(_suite.call("prompt_at", room + stations["scrap"]))
	_suite.call("press_e")
	_press(room + stations["exit"])
	_check.call(scrap > 0 and int(_money.get("money")) == 1000 - vest + scrap and not shop.call("inside"),
		"hito 4c: la casa de empeño exterior compra la chatarra y deja salir")


func _pawn_memory() -> void:
	_player.remove_meta(SCRAP)
	var shop := _enter("PawnShop")
	var room := (shop.call("interior") as Node3D).global_position + EYES
	var reply := _press(room + (shop.get("STATIONS") as Dictionary)["scrap"])
	_check.call(reply.contains("1 quedan"), "hito 4c: alejarse y volver no rellena la chatarra (%s)" % reply)
	_player.remove_meta(SCRAP)


func _safehouse() -> void:
	_player.set("health", 40.0)
	var safe := _enter("Safehouse")
	_check.call(float(_player.get("health")) == 100.0 and safe.call("is_open"),
		"hito 4c: el piso franco exterior cura a quien llega a pie")
	_car.add_to_group(&"player_vehicle")
	_press(_suite.call("front", "Safehouse", safe))
	var parked := not _car.is_in_group(&"player_vehicle") and _car.freeze \
		and _car.global_position.distance_to(safe.call("garage_position")) < 0.1
	_suite.get("spawner").call("refresh", Vector3(-5000.0, 0.0, -5000.0))
	var back: Node3D = _suite.call("mount", "Safehouse")
	_check.call(parked and back != safe and back.call("stored_vehicle") == _car,
		"hito 4c: el piso franco exterior guarda el coche y lo recuerda al volver")


func _spray() -> void:
	_money.set("money", 1000)
	_wanted.call("set_stars", 3)
	var garage: Node3D = _suite.call("mount", "PayNSpray")
	var day_night := garage.get_node(^"/root/DayNight")
	var wave: int = day_night.call("wave_at", garage.global_position)
	var neons: Dictionary = day_night.get("_lights").get("_waves")[wave]
	_check.call(not neons.is_empty() \
		and neons.values().all(func(entry: Dictionary) -> bool: return entry["ref"].get_ref() != null),
		"hito 4c: montar y soltar locales no acumula neones muertos en el ciclo de día")
	_car.global_position = garage.global_position + Vector3.UP
	_car.add_to_group(&"player_vehicle")
	DamageUtil.apply(_car, 30.0, Vector3.ZERO)
	var health := _car.get_node(^"VehicleHealth")
	var damaged: bool = health.call("is_damaged")
	garage.call("_physics_process", 0.3)
	var working: String = _suite.call("prompt_at", _car.global_position)
	garage.call("_physics_process", 2.1)
	var ready: String = _suite.call("prompt_at", _car.global_position)
	_car.remove_from_group(&"player_vehicle")
	_check.call(working.contains("reparando") and ready.contains("reparado"),
		"hito 4c: el Pay 'n' Spray exterior avisa en el HUD mientras repara y al acabar")
	_check.call(damaged and not health.call("is_damaged") and _price(ready) > 0 \
		and int(_money.get("money")) == 1000 - _price(ready) and int(_wanted.call("get_stars")) == 0 \
		and DispatchResponseSolver.workshop_code(5) == 2,
		"hito 4c: el Pay 'n' Spray exterior repara el coche por lo que anuncia ($%d) y baja 3 niveles el Código de Despacho" % _price(ready))


func _cart() -> void:
	_money.set("money", 100)
	_player.set("health", 50.0)
	var cart: Node3D = _suite.call("mount", "HotDogCart")
	var price := _price(_suite.call("prompt_at", _suite.call("front", "HotDogCart", cart)))
	_suite.call("press_e")
	_check.call(float(_player.get("health")) == 75.0 and price > 0 and int(_money.get("money")) == 100 - price,
		"hito 4c: el carrito exterior vende un perrito al precio de su aviso ($%d) y cura 25" % price)


## Tres tiros junto al cajero, por la señal real de disparo. Devuelve los billetes.
func _shoot(atm: Node3D) -> int:
	var before: int = _economy.call("spawned_bills")
	for _i in 3:
		_player.get_node(^"/root/GlobalSignals").call("emit_shot", atm.global_position + Vector3(0.0, 1.0, 3.0), 0)
	for node in _economy.get_children():
		if node.is_in_group(&"money_pickups"):
			node.free()
	return int(_economy.call("spawned_bills")) - before


func _atm() -> void:
	var atm: Node3D = _suite.call("mount", "ATM")
	var bills := _shoot(atm)
	_check.call(atm.call("is_destroyed") and bills >= 4 and int(_wanted.call("get_stars")) == 2,
		"hito 4c: el cajero exterior revienta a tiros, suelta %d billetes y suma 2 estrellas" % bills)


func _atm_memory() -> void:
	var atm: Node3D = _suite.call("mount", "ATM")
	_check.call(atm.call("is_destroyed") and _shoot(atm) == 0, "hito 4c: el cajero reventado sigue vacío al volver")
