extends "res://tools/h5_contact_arcs_stage.gd"
## Vehículos prestados en el distrito cargado, con la física corriendo: esperan al
## jugador que entra a un local, vuelven a su dueño al abandonar o cobrar y se
## pierden por golpes o por irse. Cierra las dos entregas en vehículo prestado.

const INDOORS := Vector3.DOWN * 200.0

var _car: VehicleBody3D = null
var _spot := Vector3.ZERO


func _plan() -> Array[Callable]:
	return [_go_indoors, _still_there, _abandon_driving, _on_foot, _again, _delivered,
		_load_truck, _truck_delivered]


func _go_indoors() -> void:
	_accept(NACHO, 30)
	_car = _arcs.pool.lent(ERRAND)
	_spot = _car.global_position
	_player.global_position = Solver.yard(NACHO, Solver.STAND) + INDOORS
	_wait(60)


## Un segundo entero dentro: el coche corre su propia física y el director su reloj.
func _still_there() -> void:
	var kept: bool = _arcs.is_busy() and _arcs.pool.lent(ERRAND) == _car
	var drift := _car.global_position.distance_to(_spot) if kept else INF
	_check.call(kept and drift < 3.0,
		"arcos: entrar a un local no recicla el vehículo prestado (se movió %.1f m)" % drift)
	_go(Vector3(-300.0, 0.0, 0.0))
	_check.call(not _arcs.is_busy() and _text().contains("perdiste el vehículo") \
		and _arcs.pool.lent(ERRAND) == null, "arcos: alejarse del vehículo prestado lo retira y falla")
	_accept(NACHO, 30)
	var health := (_arcs.pool.lent(ERRAND) as Node).get_node(^"VehicleHealth")
	health.health = health.max_health * 0.8
	_arcs.tick(0.1)
	_check.call(not _arcs.is_busy() and _money.money == 100 and _text().contains("dañado"),
		"arcos: el Gran Turismo golpeado hace fallar la entrega")


func _abandon_driving() -> void:
	_accept(NACHO, 30)
	_car = _arcs.pool.lent(ERRAND)
	_board(_car)
	_arcs.abandon()
	_arcs.tick(500.0)
	_check.call(_arcs.is_busy(), "arcos: a media puerta ni se abandona ni corre el tiempo")


func _on_foot() -> void:
	var drove: bool = _car.controlled
	_arcs.abandon()
	_wait(BOARDING)
	_check.call(drove and not _arcs.is_busy() and not _car.controlled \
		and _district.get("_vehicle") == null and not _car.is_in_group(&"vehicles") \
		and _reputation(NACHO) == 30,
		"arcos: abandonar al volante baja al jugador y el Gran Turismo vuelve a su dueño")


func _again() -> void:
	_accept(NACHO, 30)
	_car = _arcs.pool.lent(ERRAND)
	_board(_car)


func _delivered() -> void:
	_drive(_car, _arcs.pending[0])
	_check.call(_money.money == 450 and _reputation(NACHO) == 60,
		"arcos: entregar el Gran Turismo sin un rayón paga el segundo encargo de Nacho")
	_wait(BOARDING)


func _load_truck() -> void:
	_accept(TONO, 60)
	_car = _arcs.pool.lent(ERRAND)
	_board(_car)


func _truck_delivered() -> void:
	_drive(_car, _arcs.pending[0])
	_check.call(_car.vehicle_class == "truck" and _money.money == 550 and _arcs.arc_closed(TONO),
		"arcos: llevar el camión a la bodega cierra el arco del Capitán Toño")
	_wait(BOARDING)
	_steps.append(func() -> void: pass)  # la bajada termina antes de restaurar
