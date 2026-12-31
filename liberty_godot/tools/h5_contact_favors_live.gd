extends "res://tools/h5_contact_arcs_stage.gd"
## Nacho, Capitán Toño y Vale en el distrito cargado: una misión completa o más
## de cada uno con coches, puerto, policía y carrera reales, y el efecto medido
## del favor que abre cada arco.

const Reader := preload("res://scripts/world/contact_game_reader.gd")

var _car: VehicleBody3D = null


func _plan() -> Array[Callable]:
	return [_wanted_car, _wanted_paid, _road_test, _upgrades, _swim, _swim_paid,
		_heat, _truck, _laps, _laps_paid, _race_result, _bait, _tip]


## Coche de la prueba, aparcado en el patio del contacto.
func _test_car(kind: String, id: StringName) -> VehicleBody3D:
	return _arcs.pool.lend(&"prueba", kind, Solver.CONTACTS[id]["bay"])


# --- Nacho -------------------------------------------------------------------

## Sin berlinas en la calle, para que el encargo dependa siempre de la de reserva
## y no de lo que haya sorteado el tráfico.
func _wanted_car() -> void:
	var street := _tree.get_nodes_in_group(&"vehicles").filter(
		func(car: Node) -> bool: return Reader.class_of(car) == "ls400")
	for car: Node in street:
		car.remove_from_group(&"vehicles")
	_accept(NACHO, 0)
	_go_home(NACHO)
	for car: Node in street:
		car.add_to_group(&"vehicles")
	_check.call(_arcs.pending.size() == 1 and _arcs.view.marks() == 1 \
		and _arcs.view._beacons[0].get_node(^"Tag").text == "Este sirve",
		"arcos: Nacho señala en la calle el coche que pide y a pie no cuenta")
	_car = _test_car("ls400", NACHO)
	_car.global_position.x -= 40.0  # la salida de Nacho es también la entrega
	_board(_car)


func _wanted_paid() -> void:
	_drive(_car, _arcs.pending[0])
	_check.call(_money.money == 350 and _reputation(NACHO) == 30 and _car.controlled,
		"arcos: llevar la berlina pedida paga el primer encargo de Nacho")


func _road_test() -> void:
	_arcs.restore_state({"mecanico": 60})
	_arcs.talk(NACHO, _player)
	_car.global_position.x -= 40.0  # lejos de Nacho: la vuelta también cuenta
	_car.linear_velocity = Vector3(0.0, 0.0, 25.0)
	for i in 41:
		_arcs.tick(0.1)
	var held: bool = _arcs.step == 1
	_car.linear_velocity = Vector3.ZERO
	_drive(_car, _arcs.pending[0])
	_check.call(held and _money.money == 800 and _arcs.arc_closed(NACHO),
		"arcos: la prueba de carretera pide 4 s a 85 km/h y volver, y cierra el arco de Nacho")


## El favor por la tecla E de GameManager: instala en vez de bajarse del coche.
func _upgrades() -> void:
	_arcs.restore_state({"mecanico": 100})
	_set_money(550)
	var kerb: Vector3 = Solver.CONTACTS[NACHO]["bay"]
	kerb.x = Solver.CONTACTS[NACHO]["stand"].x  # junto a él: el patio le queda a 11 m
	_drive(_car, kerb)
	var health := _car.get_node(^"VehicleHealth")
	health.health = health.max_health - 30.0
	var torque: float = _car.drivetrain.get("_peak_torque")
	var fee: int = _tree.get_first_node_in_group(&"mod_garage").price()
	for i in 2:
		_hub.set("_stamp", -1000)
		_district.call("_refresh_near")
		if _hub.get_prompt(_player) != "":
			_district.call("_toggle_action")
	var gain: float = float(_car.drivetrain.get("_peak_torque")) / torque
	_check.call(is_equal_approx(gain, 1.15) and health.max_health == 200.0 \
		and is_equal_approx(health.health, 170.0) and _money.money == 550 - 2 * fee and _car.controlled,
		"arcos: favor de Nacho, motor x%.2f y blindaje que aguanta más golpes por $%d" % [gain, 550 - _money.money])
	_district.call("_exit_vehicle")
	_wait(BOARDING)


# --- Capitán Toño ------------------------------------------------------------

func _swim() -> void:
	_arcs.pool.retire(&"prueba")
	_accept(TONO, 0)
	_go(_arcs.pending[0] + Vector3(20.0, -8.0, 0.0))
	_player.global_position.x -= 20.0
	_wait(20)


func _swim_paid() -> void:
	var picked: bool = _arcs.step == 1 and not _player.is_swimming() \
		and _player.global_position.x < 300.0
	_go_home(TONO)
	_check.call(picked and _money.money == 400 and _reputation(TONO) == 30,
		"arcos: la caja se recoge nadando aunque te hundas, el muelle sube al jugador y Toño paga")


func _heat() -> void:
	_accept(TONO, 30)
	_go(_arcs.pending[0])
	var hot: bool = _wanted.stars == 2
	_go_home(TONO)
	var held: bool = _arcs.step == 1 and _money.money == 100
	_wanted.set_stars(0)
	_arcs.tick(0.1)
	_go_home(TONO)
	_check.call(hot and held and _money.money == 500,
		"arcos: el paquete deja Código 2 y solo se cobra tras despistar a la policía")


func _truck() -> void:
	_arcs.restore_state({"muelle": 100})
	_stand(TONO)
	_press_e()
	var truck: VehicleBody3D = _arcs.pool.lent(&"trabajo")
	_press_e()
	_check.call(truck != null and truck.vehicle_class == "truck" and not truck.is_in_group(&"traffic") \
		and _arcs.pool.lent(&"trabajo") == truck and _text().contains("despeja la salida"),
		"arcos: favor del Capitán Toño, un camión de trabajo que no es robado, de uno en uno")


# --- Vale --------------------------------------------------------------------

func _laps() -> void:
	_accept(VALE, 0)
	_car = _test_car("sports", VALE)
	_board(_car)


func _laps_paid() -> void:
	for i in 5:
		_drive(_car, _arcs.pending[0])
	_check.call(_money.money == 400 and _reputation(VALE) == 30,
		"arcos: los cinco controles en coche pagan la vuelta de reconocimiento")


## Corre la carrera callejera de verdad, primero perdida y luego ganada.
func _race_result() -> void:
	_race.set_night_override(true)
	var left: Array[int] = []
	for won: bool in [false, true]:
		_arcs.restore_state({"corredor": 30})
		_set_money(100)
		_arcs.talk(VALE, _player)
		_drive(_car, _arcs.pending[0])
		_race.start_race(_player, 100)
		_arcs.tick(0.1)
		_race.finish_race(won)
		_arcs.tick(0.1)
		left.append(_money.money)
	_check.call(left[0] == 0 and left[1] == 600 and _reputation(VALE) == 60,
		"arcos: Vale solo paga la nocturna si se gana la carrera %s" % [left])
	_district.call("_exit_vehicle")
	_wait(BOARDING)


func _bait() -> void:
	_accept(VALE, 60)
	_wanted.set_stars(2)
	_arcs.tick(44.0)
	var held: bool = _arcs.step == 0 and _text().contains("44/45")
	_arcs.tick(2.0)
	_arcs.tick(0.1)
	held = held and _arcs.step == 1
	_wanted.set_stars(0)
	_arcs.tick(0.1)
	_go_home(VALE)
	_check.call(held and _money.money == 550 and _arcs.arc_closed(VALE),
		"arcos: la carnada exige aguantar 45 s con Código 2 y despistarlos después")


func _tip() -> void:
	_wanted.set_stars(3)
	var offer := _stand(VALE)
	_press_e()
	var lowered: int = _wanted.stars
	_press_e()
	var cooled: int = _wanted.stars
	_arcs.perks.tip_ready_ms = 0
	_press_e()
	_check.call(offer.contains("pitazo") and lowered == 1 and cooled == 1 and _wanted.stars == 0,
		"arcos: favor de Vale, baja 2 niveles de Código y no repite hasta enfriarse")
