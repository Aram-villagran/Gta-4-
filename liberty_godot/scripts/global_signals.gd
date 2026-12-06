extends Node
## Señales globales para comunicación entre sistemas (tráfico, peatones, combate, policía, HUD).
## Autoload: Project Settings → Autoload → GlobalSignals

signal shots_fired(position: Vector3, weapon_type: int)
signal explosion(position: Vector3, radius: float, damage: float)
signal civilian_killed(killer)
signal player_money_pickup(position: Vector3, amount: int)
signal wanted_level_changed(level: int)
signal vehicle_damaged(vehicle, damage: float)
signal vehicle_destroyed(vehicle)
signal enter_interior(interior_name: String)
signal exit_interior()

var shots_fired_recently: bool = false
## Verdadero mientras hay una interfaz abierta (consola de trucos): los
## controladores dejan de leer el teclado para no mover al jugador al escribir.
var ui_blocking: bool = false
## Verdadero entre la muerte del jugador y su reaparición en el hospital:
## bloquea disparo, movimiento, armas y entrada a vehículos.
var is_player_dead: bool = false
var _shots_timer: float = 0.0


func _process(delta: float) -> void:
	if shots_fired_recently:
		_shots_timer -= delta
		if _shots_timer <= 0.0:
			shots_fired_recently = false


func emit_shot(position: Vector3, weapon_type: int) -> void:
	shots_fired_recently = true
	_shots_timer = 2.0
	emit_signal("shots_fired", position, weapon_type)


func emit_explosion(position: Vector3, radius: float, damage: float) -> void:
	emit_signal("explosion", position, radius, damage)


func emit_civilian_killed(killer) -> void:
	emit_signal("civilian_killed", killer)


func emit_money_pickup(position: Vector3, amount: int) -> void:
	emit_signal("player_money_pickup", position, amount)


func emit_wanted_level_changed(level: int) -> void:
	emit_signal("wanted_level_changed", level)


func emit_vehicle_damaged(vehicle, damage: float) -> void:
	emit_signal("vehicle_damaged", vehicle, damage)


func emit_vehicle_destroyed(vehicle) -> void:
	emit_signal("vehicle_destroyed", vehicle)


func emit_enter_interior(name: String) -> void:
	emit_signal("enter_interior", name)


func emit_exit_interior() -> void:
	emit_signal("exit_interior")