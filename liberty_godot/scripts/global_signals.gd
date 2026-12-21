extends Node
## Señales globales para comunicación entre sistemas (tráfico, peatones, combate, policía, HUD).
## Autoload: Project Settings → Autoload → GlobalSignals

signal shots_fired(position: Vector3, weapon_type: int)
signal player_noise(position: Vector3, radius: float, delta_threat: float)
signal explosion(position: Vector3, radius: float, damage: float)
## Choque del coche que conduce el jugador (delta_v en m/s).
signal vehicle_crash(vehicle: VehicleBody3D, delta_v: float)
signal civilian_killed(killer)
signal player_money_pickup(position: Vector3, amount: int)
signal wanted_level_changed(level: int)
signal threat_state_changed(state: String)
signal vehicle_damaged(vehicle, damage: float)
signal vehicle_destroyed(vehicle)
signal vehicle_sunk(vehicle)
signal vehicle_fire_started(vehicle)
signal vehicle_extinguished(vehicle)
signal enter_interior(interior_name: String)
signal exit_interior()
signal pedestrian_down(pedestrian, position: Vector3)
signal pedestrian_revived(pedestrian)
signal theft_attempt(vehicle)
signal melee_toggled(active: bool)
signal witness_call_started(pedestrian, position: Vector3)
signal witness_call_completed(pedestrian)
signal player_damaged(amount: float, direction: Vector3)
signal player_respawned()

var shots_fired_recently: bool = false
var last_shot_position := Vector3.ZERO
var last_shot_weapon := 0
## Verdadero mientras hay una interfaz abierta (consola de trucos): los
## controladores dejan de leer el teclado para no mover al jugador al escribir.
var ui_blocking: int = 0
## Verdadero entre la muerte del jugador y su reaparición en el hospital:
## bloquea disparo, movimiento, armas y entrada a vehículos.
var is_player_dead: bool = false
## Autoría de la explosión que se está emitiendo; válida dentro de `explosion`.
var explosion_by_player: bool = false
## Unidades K-9 activadas desde la consola F1: los perros salen desde 3 estrellas.
var k9_enabled: bool = false
## Verdadero mientras el jugador pelea con los puños: bloquea el salto de espacio
## para que esa tecla haga el esquive lateral.
var melee_mode: bool = false
var _shots_timer: float = 0.0


func _process(delta: float) -> void:
	if shots_fired_recently:
		_shots_timer -= delta
		if _shots_timer <= 0.0:
			shots_fired_recently = false


func emit_shot(position: Vector3, weapon_type: int) -> void:
	shots_fired_recently = true
	_shots_timer = 2.0
	last_shot_position = position
	last_shot_weapon = weapon_type
	emit_signal("shots_fired", position, weapon_type)


## Ruido de un disparo del jugador; el helicóptero usa solo emit_shot.
func emit_player_noise(position: Vector3, radius: float, delta_threat: float) -> void:
	emit_signal("player_noise", position, radius, delta_threat)


func emit_explosion(position: Vector3, radius: float, damage: float,
		by_player := false) -> void:
	explosion_by_player = by_player
	emit_signal("explosion", position, radius, damage)


func emit_vehicle_crash(vehicle: VehicleBody3D, delta_v: float) -> void:
	emit_signal("vehicle_crash", vehicle, delta_v)


func emit_civilian_killed(killer) -> void:
	emit_signal("civilian_killed", killer)


func emit_money_pickup(position: Vector3, amount: int) -> void:
	emit_signal("player_money_pickup", position, amount)


func emit_wanted_level_changed(level: int) -> void:
	emit_signal("wanted_level_changed", level)


func emit_threat_state_changed(state: String) -> void:
	emit_signal("threat_state_changed", state)


func emit_vehicle_damaged(vehicle, damage: float) -> void:
	emit_signal("vehicle_damaged", vehicle, damage)


func emit_vehicle_destroyed(vehicle) -> void:
	emit_signal("vehicle_destroyed", vehicle)


func emit_vehicle_sunk(vehicle) -> void:
	emit_signal("vehicle_sunk", vehicle)


func emit_vehicle_fire_started(vehicle) -> void:
	emit_signal("vehicle_fire_started", vehicle)


func emit_vehicle_extinguished(vehicle) -> void:
	emit_signal("vehicle_extinguished", vehicle)


func emit_pedestrian_down(pedestrian, position: Vector3) -> void:
	emit_signal("pedestrian_down", pedestrian, position)


func emit_pedestrian_revived(pedestrian) -> void:
	emit_signal("pedestrian_revived", pedestrian)


func emit_theft_attempt(vehicle) -> void:
	emit_signal("theft_attempt", vehicle)


func emit_melee_toggled(active: bool) -> void:
	emit_signal("melee_toggled", active)


func emit_witness_call_started(pedestrian, position: Vector3) -> void:
	emit_signal("witness_call_started", pedestrian, position)


func emit_witness_call_completed(pedestrian) -> void:
	emit_signal("witness_call_completed", pedestrian)


func emit_player_damaged(amount: float, direction: Vector3) -> void:
	emit_signal("player_damaged", amount, direction)


## El jugador ha revivido en el hospital: los interiores resetan su estado.
func emit_player_respawned() -> void:
	emit_signal("player_respawned")


func emit_enter_interior(name: String) -> void:
	emit_signal("enter_interior", name)


func push_ui_block() -> void:
	ui_blocking += 1


func pop_ui_block() -> void:
	ui_blocking = maxi(ui_blocking - 1, 0)


func is_ui_blocking() -> bool:
	return ui_blocking > 0


func emit_exit_interior() -> void:
	emit_signal("exit_interior")