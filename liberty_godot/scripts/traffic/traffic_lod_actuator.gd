class_name TrafficLodActuator
extends RefCounted

## Publica la cadencia LOD determinista del tráfico (P3.5) y contabiliza cuántos
## vehículos entran en su tick de física. No toca `set_physics_process` ni
## `visible`: el dueño único del nodo es sim_director.gd, que conoce los chunks
## activos, la franja 40/80/160 m y ya integra a mano el tráfico lejano con el
## tiempo real transcurrido (`paso`), sin cámara lenta. Aquí solo se decide qué
## coche "toca" este tick y se audita el reparto.
##
## La cadencia 1/4 (INTERVAL) y 1/12 (DATA) es la misma que usa el solver C++:
## una única definición para ambos mundos, sin dos dueños del mismo nodo.

const INTERVAL_STEP_MOD: int = 4
const DATA_STEP_MOD: int = 12

var _stepped_this_tick: int = 0
var _throttled_this_tick: int = 0


func begin_tick() -> void:
	_stepped_this_tick = 0
	_throttled_this_tick = 0


func should_step_tier(tier: int, tick_index: int, slot_index: int) -> bool:
	if tier <= TrafficLodTierSolver.Tier.SIMPLIFIED:
		return true
	if tier == TrafficLodTierSolver.Tier.INTERVAL:
		return ((tick_index + slot_index) % INTERVAL_STEP_MOD) == 0
	return ((tick_index + slot_index) % DATA_STEP_MOD) == 0


## Devuelve si al vehículo le toca este tick y actualiza los contadores.
## El llamante no debe encender/apagar el nodo: sim_director.gd ya lo hace.
func apply_to_vehicle(
	vehicle: Node3D,
	tier: int,
	tick_index: int,
	slot_index: int
) -> bool:
	if not NodeHealthGuard.is_alive(vehicle):
		return false
	var step_now: bool = should_step_tier(tier, tick_index, slot_index)
	if step_now:
		_stepped_this_tick += 1
	else:
		_throttled_this_tick += 1
	return step_now


func get_stepped_count() -> int:
	return _stepped_this_tick


func get_throttled_count() -> int:
	return _throttled_this_tick
