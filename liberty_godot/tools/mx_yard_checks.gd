extends "res://tools/mx_live_checks.gd"
## Deshuesadero de la carretera en la partida viva: sitio libre, venta con la tecla E,
## retirada segura del coche y los casos que no se pagan.

const CityConfig := preload("res://scripts/world/city_config.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"

var _yard: Node3D = null


func run() -> void:
	_yard = _world.get_node("ChopYard")
	await _check_yard_place()
	await _check_yard_sale()
	await _check_yard_refusals()


## El patio está junto a la carretera, en el radar y sin nada sólido encima.
func _check_yard_place() -> void:
	var at := _yard.global_position
	_check.call(CityConfig.neighborhood_at(at) == &"carretera" and not CityConfig.on_street(at, 0.0) \
		and _yard.is_in_group("map_markers") and _yard.get_meta("map_label") == "Deshuesadero",
		"identidad mx: el deshuesadero está en la carretera, fuera del asfalto y en el radar")
	await _tree.physics_frame
	var query := PhysicsShapeQueryParameters3D.new()
	var room := BoxShape3D.new()
	room.size = Vector3(17.0, 2.4, 6.0)
	query.shape = room
	query.collision_mask = 1
	query.transform.origin = at + Vector3(-2.0, 1.4, 0.0)
	var hits: Array = _district.get_world_3d().direct_space_state.intersect_shape(query)
	_check.call(hits.is_empty(), "identidad mx: del arcén al fondo del patio no hay obstáculos %s" % [hits])


func _wait_gone(car) -> void:
	for _i in 180:
		await _tree.physics_frame
		if not is_instance_valid(car) or not car.is_in_group(&"traffic"):
			return


func _check_yard_sale() -> void:
	var pad := _yard.global_position + Vector3.UP
	var car := _street_car("suv_family", &"carretera", pad)
	_board(car)
	var offer: String = _yard.get_prompt(_player)
	var paid := _press_e()
	var leaving: bool = _player.is_boarding() and _district._vehicle == null
	_check.call(leaving and not VehicleAccess.can_board(car),
		"identidad mx: al entregarlo el jugador se baja solo y nadie puede volver a subirse")
	_check.call(paid == 370 and _dollars(offer) == 370 and offer.contains("Serrana Doble Cabina"),
		"identidad mx: el deshuesadero paga lo que anuncia (%s)" % offer)
	var twice := _press_e()
	await _wait_gone(car)
	var gone := not is_instance_valid(car) or not car.visible
	_check.call(gone and _player.active and twice == 0 and _press_e() == 0,
		"identidad mx: el coche entregado desaparece y no se cobra dos veces")


## Pulsa E como el jugador y devuelve lo que ha cobrado.
func _press_e() -> int:
	var before: int = _money.money
	_world.get_node("InteractHub")._stamp = -1000
	_district._toggle_action()
	return int(_money.money) - before


## Placa caliente y daño rebajan el pago. El coche propio y los de atrezo no se compran.
func _check_yard_refusals() -> void:
	var pad := _yard.global_position + Vector3.UP
	var wrecked := _street_car("suv_family", &"carretera", pad)
	_board(wrecked)
	wrecked.get_node("VehicleHealth").health *= 0.5
	var worn := _dollars(_yard.get_prompt(_player))
	wrecked.get_node("VehicleHealth").health *= 2.0
	_wanted.set_stars(2)
	var hot: String = _yard.get_prompt(_player)
	_wanted.clear_wanted()
	_check.call(worn == 231 and _dollars(hot) == 167 and hot.contains("placa caliente"),
		"identidad mx: el daño y la búsqueda activa rebajan el pago ($%d y $%d)" % [worn, _dollars(hot)])
	_leave(wrecked)
	wrecked.queue_free()
	var own: VehicleBody3D = load(OWN_SCENE).instantiate()
	own.position = pad
	_district.add_child(own)
	_board(own)
	var paid := _press_e()
	_check.call(paid == 0 and _district._vehicle == null and is_instance_valid(own) \
		and not own.is_in_group("wrecks"), "identidad mx: el sedán propio no se vende, E solo baja al jugador")
	while _player.is_boarding():
		await _tree.physics_frame
	own.queue_free()
