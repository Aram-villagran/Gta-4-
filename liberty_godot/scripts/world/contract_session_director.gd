class_name ContractSessionDirector
extends Node
## Máquina de estados de un contrato: paradas en orden, tiempo, condiciones de
## llegada y pago. No toca el mundo: contract_world_runtime.gd la avanza en cada
## tick (sin asignar memoria) y le da la posición, el coche y las estrellas.

const Solver := preload("res://scripts/world/street_contract_solver.gd")

enum SessionState {
	IDLE = 0,
	ACTIVE = 1,
	COMPLETED = 2,
	FAILED = 3
}

const ARRIVAL_RADIUS_SQ := 64.0
## La caja de una recuperación se recoge a pie y de cerca.
const PICKUP_RADIUS_SQ := 9.0
const MIN_VEHICLE_HP_RATIO := 0.05

var state: int = SessionState.IDLE
var active_kind: int = 0
var active_district: StringName = &"chihuahua"
var stops: Array[Vector3] = []
var stop_index: int = 0
var par_time_s: float = 0.0
var remaining_time_s: float = 0.0
var base_payout: int = 0
var last_payout: int = 0
## Motivo del fallo: &"timeout", &"vehicle_wrecked" o &"used_vehicle".
var last_fail_reason: StringName = &""


func start_contract(contract: Dictionary) -> bool:
	if state == SessionState.ACTIVE or contract.is_empty() or contract["stops"].is_empty():
		return false
	reset_session()
	state = SessionState.ACTIVE
	active_kind = contract["kind"]
	active_district = contract["district"]
	stops.assign(contract["stops"])
	par_time_s = contract["par_time_s"]
	remaining_time_s = par_time_s
	base_payout = contract["base_payout"]
	return true


func step_contract(delta_s: float, player_pos: Vector3, in_vehicle: bool,
		vehicle_hp_ratio: float, dispatch_code: int) -> int:
	if state != SessionState.ACTIVE:
		return state
	remaining_time_s = maxf(remaining_time_s - maxf(0.0, delta_s), 0.0)
	# El estado del coche solo cuenta en la entrega de vehículo limpio.
	var hp := vehicle_hp_ratio \
		if active_kind == Solver.ContractKind.CLEAN_VEHICLE_DELIVERY else 1.0
	if in_vehicle and hp <= MIN_VEHICLE_HP_RATIO:
		return _fail(&"vehicle_wrecked")
	if in_vehicle and active_kind == Solver.ContractKind.STREET_SPRINT:
		return _fail(&"used_vehicle")
	if remaining_time_s <= 0.0:
		return _fail(&"timeout")
	if not _at_stop(player_pos, in_vehicle):
		return state
	stop_index += 1
	if stop_index == stops.size():
		last_payout = Solver.compute_contract_payout(base_payout, active_district,
			remaining_time_s, par_time_s, hp, dispatch_code)
		state = SessionState.COMPLETED
	return state


## ¿Se cumple la parada actual? La entrega exige llegar al volante y la caja de
## una recuperación, bajarse del coche.
func _at_stop(player_pos: Vector3, in_vehicle: bool) -> bool:
	var reach_sq := ARRIVAL_RADIUS_SQ
	if active_kind == Solver.ContractKind.CLEAN_VEHICLE_DELIVERY and not in_vehicle:
		return false
	if active_kind == Solver.ContractKind.STREET_RECOVERY and stop_index == 0:
		if in_vehicle:
			return false
		reach_sq = PICKUP_RADIUS_SQ
	return player_pos.distance_squared_to(stops[stop_index]) <= reach_sq


func _fail(reason: StringName) -> int:
	last_fail_reason = reason
	state = SessionState.FAILED
	return state


func reset_session() -> void:
	state = SessionState.IDLE
	active_kind = 0
	stops.clear()
	stop_index = 0
	par_time_s = 0.0
	remaining_time_s = 0.0
	base_payout = 0
	last_payout = 0
	last_fail_reason = &""
