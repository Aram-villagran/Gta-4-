extends "res://tools/mx_live_checks.gd"
## Identidad por barrio en la partida viva: el reparto de la flota, el nombre del coche
## al subirse y los precios según dónde está el local. El deshuesadero va en
## mx_yard_checks.gd y la conducción en mx_handling_checks.gd.

const DistrictEconomy := preload("res://scripts/world/district_economy.gd")
const Fleet := preload("res://scripts/vehicle/mx_fleet_identity.gd")
const Economy := preload("res://scripts/world/mx_district_economy.gd")
## Carretera abierta, lejos de comercios y cruces.
const SOUTH := Vector3(8.0, 1.0, 2000.0)


func run() -> void:
	_check_mix()
	_check_boarding_notice()
	_check_prices()
	_check_cart()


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


func _label_price(shop: Node, title: String) -> int:
	for label in shop.find_children("*", "Label3D", true, false):
		if label.text.begins_with(title):
			return _dollars(label.text)
	return -1


## Los locales de El Paso cobran más que los de Juárez, y lo rotulado es lo cobrado.
func _check_prices() -> void:
	_money.add(2000)
	var garage: Node3D = _world.get_node("ModGarage")
	var fee: int = garage.price()
	_check.call(fee == Economy.price_at(garage.COST, garage.global_position, Economy.WORKSHOP) \
		and _label_price(garage, "MOTOR") == fee,
		"identidad mx: el taller de Chihuahua rotula lo que cobra ($%d)" % fee)
	var pawn := _world.get_node("PawnShop")
	var vest: int = pawn.price_of(pawn.PRICE_VEST)
	var before: int = _money.money
	_player.add_armor(-200.0)
	pawn.buy_heavy_vest(_player)
	_check.call(before - int(_money.money) == vest and _dollars(pawn._spot_prompt("vest")) == vest \
		and _label_price(pawn, "CHALECO") == vest and vest < pawn.PRICE_VEST,
		"identidad mx: el empeño de Juárez anuncia y cobra el chaleco a $%d" % vest)
	var here: Vector3 = pawn.global_position
	var texas := Vector3(here.x, here.y, -5500.0)
	_check.call(Economy.price_at(100, here) == 95 and Economy.price_at(100, texas) == 130,
		"identidad mx: el mismo artículo cuesta $95 en Juárez y $130 en El Paso")


func _check_cart() -> void:
	var cart: Node = _world.get_node("StreetEconomy").carts()[0]
	_player.global_position = cart.global_position + Vector3(0.0, 1.0, 1.0)
	var before: int = _money.money
	var offer: String = cart.get_prompt(_player)
	cart.interact(_player)
	_check.call(before - int(_money.money) == cart.price() and _dollars(offer) == cart.price() \
		and _label_price(cart, "HOT DOGS") == cart.price(),
		"identidad mx: el carrito anuncia y cobra el perrito a $%d" % cart.price())
