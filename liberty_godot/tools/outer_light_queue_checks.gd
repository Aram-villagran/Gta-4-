extends "res://tools/outer_traffic_light_checks.gd"
## Cola en un rojo lejano: con el jugador a 66 m, PhysicsBubble congela los coches
## y no corre su IA. Aun así paran, no se meten unos en otros y arrancan en verde.

const STATE_PATH := "res://scripts/world/sim_vehicle_state.gd"
const FAR_PLAYER := Vector3(-8.0, 1.0, 66.0)
const LEAD_START := 20.0
const FOLLOW_START := 29.0
const SETTLE_TIME := 8.0

var _follower: Node3D = null


func advance(delta: float) -> void:
	_time += delta
	match _step:
		0: _start()
		1: _wait_queue()
		2: _wait_release_all()
		3: _finish()


## Dos coches lanzados cuando el semáforo de su calle ya está en rojo.
func _start() -> void:
	_traffic.freeze(_tree)
	_find_scene()
	_take_crossing(FAR_PLAYER)
	_isolate(_light)
	_car = _spawn_car(LEAD_START)
	_follower = _spawn_car(FOLLOW_START)
	for car: RigidBody3D in [_car, _follower]:
		car.linear_velocity = Vector3(CRUISE, 0.0, 0.0)
	_next()


func _wait_queue() -> void:
	_set_cycle(_light, 1.0)
	if _time < SETTLE_TIME:
		return
	_check.call(_car.get("freeze") and _ahead() > 8.0 and _ahead() < 14.0,
		"hito 4c: un coche lejano no se salta el rojo recién puesto (a %.1f m del centro)" % _ahead())
	var gap := _car.global_position.x - _follower.global_position.x
	_check.call(gap > 5.0 and gap < 10.0,
		"hito 4c: el segundo de la cola espera detrás, no dentro del primero (%.1f m)" % gap)
	_next()


func _wait_release_all() -> void:
	_set_cycle(_light, 14.0)
	var passed := _follower.global_position.x > CROSSING.x
	if _time < GO_TIMEOUT and not passed:
		return
	_check.call(passed, "hito 4c: en verde la cola lejana arranca entera")
	_check_twins()
	_follower.free()
	_next()


## Dos coches en el mismo punto exacto (el reciclado lejano los suelta así): uno
## sigue y el otro espera, o irían fundidos hasta el siguiente cruce.
func _check_twins() -> void:
	_car.global_position += Vector3(5000.0, 0.0, 0.0)  # sin otros coches delante
	_follower.global_transform = _car.global_transform
	var total := 0.0
	for car: Node3D in [_car, _follower]:
		car.set("ai_target_speed", CRUISE)
		load(STATE_PATH).call("_guardar_cola", car)
		total += float(car.get("ai_target_speed"))
	_check.call(is_equal_approx(total, CRUISE),
		"hito 4c: de dos coches en el mismo punto solo avanza uno (%.1f m/s en total)" % total)
