extends "res://tools/mx_live_checks.gd"
## Deshuesadero de Industrial en la partida viva: sitio libre, venta con la tecla E,
## retirada segura del coche y los casos que no se pagan.

const CityConfig := preload("res://scripts/world/city_config.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const BUILDER_PATH := "res://scripts/world/chunk_builder.gd"
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
const YARD_BLOCK := Vector2i(0, 6)

var _yard: Node3D = null


func run() -> void:
	_yard = _world.get_node("ChopYard")
	await _check_yard_place()
	await _check_yard_sale()
	await _check_yard_refusals()


## El patio está en una manzana industrial, en el radar y sin nada sólido encima.
func _check_yard_place() -> void:
	var at := _yard.global_position
	var pad := at - CityConfig.block_center(YARD_BLOCK.x, YARD_BLOCK.y)
	_check.call(CityConfig.chunk_at(at) == YARD_BLOCK and CityConfig.neighborhood_at(at) == &"industrial" \
		and not CityConfig.is_core(YARD_BLOCK.x, YARD_BLOCK.y) and absf(pad.x) + 6.6 < 18.0 \
		and absf(pad.z) + 3.6 < 18.0 and _yard.is_in_group("map_markers") \
		and _yard.get_meta("map_label") == "Deshuesadero",
		"identidad mx: el deshuesadero está en Industrial, fuera de la calzada y en el radar")
	var block: Node3D = load(BUILDER_PATH).build_collision(YARD_BLOCK.x, YARD_BLOCK.y, _district)
	await _tree.physics_frame
	await _tree.physics_frame
	var query := PhysicsShapeQueryParameters3D.new()
	var room := BoxShape3D.new()
	room.size = Vector3(17.0, 2.4, 6.0)
	query.shape = room
	query.collision_mask = 1
	query.transform.origin = at + Vector3(-2.0, 1.4, 0.0)
	var hits: Array = _district.get_world_3d().direct_space_state.intersect_shape(query)
	_check.call(hits.is_empty(), "identidad mx: del bordillo oeste al fondo del patio no hay obstáculos %s" % [hits])
	block.queue_free()


func _wait_gone(car) -> void:
	for _i in 180:
		await _tree.physics_frame
		if not is_instance_valid(car):
			return


func _check_yard_sale() -> void:
	var pad := _yard.global_position + Vector3.UP
	var before := _district.get_children()
	var car := _street_car("suv_family", &"industrial", pad)
	_board(car)
	var offer: String = _yard.get_prompt(_player)
	var population := _tree.get_node_count_in_group(&"traffic")
	var paid := _press_e()
	var leaving: bool = _player.is_boarding() and _district._vehicle == null
	_check.call(leaving and not VehicleAccess.can_board(car),
		"identidad mx: al entregarlo el jugador se baja solo y nadie puede volver a subirse")
	_check.call(paid == 370 and _dollars(offer) == 370 and offer.contains("Serrana Doble Cabina"),
		"identidad mx: el deshuesadero paga lo que anuncia (%s)" % offer)
	var twice := _press_e()
	await _wait_gone(car)
	var fresh := _new_car(before, null)
	_check.call(not is_instance_valid(car) and _player.active and twice == 0 and _press_e() == 0,
		"identidad mx: el coche entregado desaparece y no se cobra dos veces")
	_check.call(fresh != null and _ring(fresh) and _tree.get_node_count_in_group(&"traffic") == population,
		"identidad mx: otro coche ocupa su plaza lejos del jugador")
	if fresh != null:
		fresh.queue_free()


## Pulsa E como el jugador y devuelve lo que ha cobrado.
func _press_e() -> int:
	var before: int = _money.money
	_world.get_node("InteractHub")._stamp = -1000
	_district._toggle_action()
	return int(_money.money) - before


## Placa caliente y daño rebajan el pago. El coche propio y los de atrezo no se compran.
func _check_yard_refusals() -> void:
	var pad := _yard.global_position + Vector3.UP
	var wrecked := _street_car("suv_family", &"industrial", pad)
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
