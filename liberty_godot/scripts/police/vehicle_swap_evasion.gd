extends Node
## Cambiar de coche en plena búsqueda despista a la policía. Regla: cada vez que
## la policía ve al jugador, puede ganar un único alivio, conduciendo sin que le
## vean un coche que ella no le conoce. Volver al mismo coche o alternar dos ya
## conocidos no baja nada. Lo monta police_spawner.gd.

const Dispatch := preload("res://scripts/police/dispatch_response_solver.gd")

const CHECK_INTERVAL := 0.1
## Un avistamiento es "ahora" hasta este tiempo: la patrulla mira cada 0,25 s.
const SEEN_WINDOW := 0.5
## Segundos sin que le vean para que el coche nuevo cuente como desconocido.
const UNSEEN_TIME := 3.0

## Coches (id de instancia) que la policía relaciona con el jugador.
var _known := {}
## Hay un avistamiento que todavía no se ha despistado.
var _armed := false
var _timer := 0.0
var _boarding: Node = null


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	_update()


func _update() -> void:
	if WantedManager.stars <= 0:
		_known.clear()
		_armed = false
		return
	var car := _driven_car_id()
	var unseen := WantedManager.unseen_for()
	if unseen <= SEEN_WINDOW:
		_armed = true
		if car != 0:
			_known[car] = true
		return
	if not _armed or car == 0 or _known.has(car):
		return
	var relieved := Dispatch.apply_vehicle_swap_evasion(
		WantedManager.threat, unseen < UNSEEN_TIME)
	if relieved < WantedManager.threat:
		_armed = false
		_known[car] = true
		WantedManager.set_threat(relieved)


## Id del coche que conduce el jugador, o 0 a pie.
func _driven_car_id() -> int:
	if not is_instance_valid(_boarding):
		var player := get_tree().get_first_node_in_group("player")
		_boarding = player.get_node_or_null("VehicleBoarding") if player != null else null
	if _boarding == null or not bool(_boarding.call("driving")):
		return 0
	var car: Variant = _boarding.get("_vehiculo")
	return (car as Node).get_instance_id() if is_instance_valid(car) else 0
