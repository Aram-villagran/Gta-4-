extends "res://tools/mx_live_checks.gd"
## Identidad por barrio en la partida viva: la flota que reaparece en cada zona, el
## nombre del coche al subirse y los precios según dónde está el local. El
## deshuesadero va en mx_yard_checks.gd y la conducción en mx_handling_checks.gd.

const DistrictEconomy := preload("res://scripts/world/district_economy.gd")
const Fleet := preload("res://scripts/vehicle/mx_fleet_identity.gd")
const RESPAWN_PATH := "res://scripts/traffic/traffic_respawn.gd"
## A 180 m de aquí todo es Industrial: cualquier plaza de reciclado cae en su barrio.
const SOUTH := Vector3(-75.0, 1.0, 430.0)
const INDUSTRIAL_LOT := Vector3(-25.0, 0.18, 300.0)


func run() -> void:
	_check_mix()
	await _check_respawn()
	_check_boarding_notice()
	_check_prices()
	_check_outer_shops()


## Reparto real de pick_model(), que es quien elige cada coche del tráfico.
func _check_mix() -> void:
	for hood in Fleet.MIX:
		var counts := [0, 0, 0, 0, 0]
		for i in 1000:
			counts[Fleet.archetype_of(DistrictEconomy.pick_model(hood, (i + 0.5) / 1000.0))] += 1
		var exact := true
		for archetype in counts.size():
			exact = exact and counts[archetype] == int(Fleet.MIX[hood][archetype]) * 10
		_check.call(exact, "identidad mx: el tráfico de %s sigue su reparto %s" % [hood, counts])


## Un coche del centro que reaparece en Industrial deja su plaza a uno del barrio.
func _check_respawn() -> void:
	var respawn: GDScript = load(RESPAWN_PATH)
	_player.global_position = SOUTH
	await _tree.physics_frame
	var before := _district.get_children()
	var car := _street_car("aston_gt", &"centro", SOUTH + Vector3(0.0, 0.0, -300.0))
	respawn._model_rng.seed = 7
	respawn._next_swap_ms = 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var expected: String = DistrictEconomy.pick_model(&"industrial", dice.randf())
	car._recycle()
	var fresh := _new_car(before, car)
	_check.call(car.is_queued_for_deletion() and fresh != null and fresh.vehicle_class == expected \
		and fresh.get_meta(&"neighborhood") == &"industrial" and _ring(fresh),
		"identidad mx: al reaparecer en Industrial el coche del centro cede su plaza a un %s" % expected)
	var stolen := _street_car("aston_gt", &"centro", SOUTH + Vector3(20.0, 0.0, -300.0))
	stolen.get_node("TheftReaction").intercept(_player)
	stolen._recycle()
	_check.call(not _ring(stolen), "identidad mx: tras un cambio de modelo los demás coches esperan su turno")
	respawn._next_swap_ms = 0
	stolen._recycle()
	_check.call(not stolen.is_queued_for_deletion() and _ring(stolen),
		"identidad mx: el coche que ya robó el jugador conserva su modelo")
	stolen.queue_free()
	if fresh != null:
		fresh.queue_free()


func _check_boarding_notice() -> void:
	var car := _street_car("suv_family", &"industrial", SOUTH + Vector3(3.0, 0.0, 0.0))
	car.get_node("TheftReaction").set_reaction("panic")
	_board(car)
	_district._physics_process(0.0)
	var shown: String = _district.hud._prompt.text
	_check.call(shown.contains("Serrana Doble Cabina") and shown.contains("pánico"),
		"identidad mx: al subir, el HUD nombra el coche y la reacción del dueño (%s)" % shown)
	_leave(car)
	car.queue_free()


## Locales del núcleo, todos en el centro (x1,25): lo anunciado es lo cobrado.
func _check_prices() -> void:
	_money.add(2000)
	var pawn := _world.get_node("PawnShop")
	var before: int = _money.money
	_player.add_armor(-200.0)
	pawn.buy_heavy_vest(_player)
	_check.call(before - int(_money.money) == 105 and _dollars(pawn._spot_prompt("vest")) == 105 \
		and _label_price(pawn, "CHALECO") == 105,
		"identidad mx: el empeño del centro anuncia y cobra el chaleco a $105")
	var cart: Node = _world.get_node("StreetEconomy").carts()[0]
	_player.global_position = cart.global_position + Vector3(0.0, 1.0, 1.0)
	before = _money.money
	var offer: String = cart.get_prompt(_player)
	cart.interact(_player)
	_check.call(before - int(_money.money) == 13 and _dollars(offer) == 13 \
		and _label_price(cart, "HOT DOGS") == 13,
		"identidad mx: el carrito del centro anuncia y cobra el perrito a $13")
	var spray: Node3D = _district.pay_n_spray
	_player.global_position = SOUTH
	var core: int = spray.price()
	var spot := spray.global_position
	spray.global_position = INDUSTRIAL_LOT
	var outer: int = spray.price()
	spray.global_position = spot
	_check.call(core == 188 and outer == 108,
		"identidad mx: el Pay 'n' Spray cobra por su barrio, no por el del jugador ($%d y $%d)" % [core, outer])


func _label_price(shop: Node, title: String) -> int:
	for label in shop.find_children("*", "Label3D", true, false):
		if label.text.begins_with(title):
			return _dollars(label.text)
	return -1


## Un local montado en una manzana exterior toma la tarifa de su barrio sin tocarlo.
func _check_outer_shops() -> void:
	var pawn := _outer_shop("res://scripts/world/pawn_shop.gd", INDUSTRIAL_LOT)
	_check.call(_label_price(pawn, "CHALECO") == 71 and _dollars(pawn._spot_prompt("vest")) == 71,
		"identidad mx: el mismo empeño en Industrial vende el chaleco a $71")
	pawn.queue_free()
	var core := _world.get_node("ModGarage")
	var garage := _outer_shop("res://scripts/world/mod_garage.gd", INDUSTRIAL_LOT)
	_check.call(_label_price(core, "MOTOR") == 250 and _label_price(garage, "MOTOR") == 145 \
		and garage.price() == 145, "identidad mx: el taller rotula $250 en el centro y $145 en Industrial")
	garage.queue_free()
	var loot: Array[int] = []
	for anchor: Vector3 in [Vector3.ZERO, INDUSTRIAL_LOT]:
		var street := _outer_shop("res://scripts/world/street_economy.gd", anchor)
		street.smash(street.atms()[0])
		loot.append(0)
		for bill in street.find_children("*", "Area3D", true, false):
			loot[-1] += bill.amount
		street.queue_free()
	_wanted.clear_wanted()
	_check.call(absf(float(loot[0]) / float(loot[1]) - 1.25 / 0.85) < 0.05,
		"identidad mx: el mismo cajero suelta más dinero en el centro que en Industrial %s" % [loot])


func _outer_shop(path: String, anchor: Vector3) -> Node3D:
	var shop := Node3D.new()
	shop.set_script(load(path))
	shop.setup(anchor)
	_district.add_child(shop)
	return shop
