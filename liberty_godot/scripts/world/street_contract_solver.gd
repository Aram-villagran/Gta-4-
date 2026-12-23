class_name StreetContractSolver
extends RefCounted
## Contratos callejeros: clase, paradas, tiempo par y pago. Cálculo puro y
## determinista por (barrio, origen, semilla). La rejilla, los barrios, el agua y
## el núcleo son los de city_config.gd. Se consulta al ofrecer o cobrar un
## contrato, nunca por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")

enum ContractKind {
	TIMED_COURIER = 0,
	CLEAN_VEHICLE_DELIVERY = 1,
	DISTRICT_PATROL_ESCORT = 2,
	STREET_RECOVERY = 3,
	STREET_SPRINT = 4  # solo lo lanza el encuentro del reto de sprint
}

## Patio noreste de la manzana (x 3..18, z -18..1), en coordenadas locales: acera
## abierta a la calle que no pisa ningún solar de BuildingVarietySolver, mueble
## de block_furniture.gd ni local de slice7_bootstrap.gd.
const YARD := Vector3(15.0, CityConfig.SIDEWALK_HEIGHT, -7.0)
## Manzanas con punto de contratos: una por barrio, en el orden de NEIGHBORHOODS.
const BOARD_BLOCKS: Array[Vector2i] = [
	Vector2i(1, 1), Vector2i(-5, 1), Vector2i(1, 7), Vector2i(7, 4)]
## Las ocho manzanas vecinas en sentido horario: una patrulla las recorre en orden.
const RING: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
const MID_COL := (CityConfig.COLS_MIN + CityConfig.COLS_MAX) / 2
const MID_ROW := (CityConfig.ROWS_MIN + CityConfig.ROWS_MAX) / 2
const MIN_BLOCK_SPAN := 6
const PATROL_STOPS := 3
const PATROL_REACH := 2

const AVG_CITY_SPEED_MPS := 13.5
const BASE_TIME_SLACK_S := 18.0
## Holgura por clase: la mensajería va justa, el coche hay que conseguirlo y
## cuidarlo, la patrulla frena en cada control y la recuperación se baja a pie.
const TIME_FACTOR: Array[float] = [1.0, 1.4, 1.2, 1.25]
## Reto a pie: el esprint da 9 m/s y hay que rodear edificios.
const SPRINT_MPS := 5.0
const SPRINT_SLACK_S := 4.0
const MAX_TIME_BONUS_RATIO := 0.35
const CLEAN_DISPATCH_BONUS := 1.20


static func _sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value


## Manzana en tierra firme, fuera del núcleo (sus patios los ocupan los locales)
## y sin punto de contratos.
static func is_open_block(block: Vector2i) -> bool:
	return CityConfig.in_bounds(block.x, block.y) \
		and not CityConfig.is_core(block.x, block.y) \
		and not CityConfig.is_harbor(block.x, block.y) and not block in BOARD_BLOCKS


## Punto de acera de la manzana donde van destinos, quioscos y encuentros.
static func yard_point(block: Vector2i) -> Vector3:
	return CityConfig.block_center(block.x, block.y) + YARD


static func _pick_kind_for_district(district: StringName, roll: int) -> int:
	var r := posmod(roll, 100)
	match district:
		&"industrial":
			if r < 45:
				return ContractKind.CLEAN_VEHICLE_DELIVERY
			if r < 80:
				return ContractKind.STREET_RECOVERY
			return ContractKind.TIMED_COURIER
		&"puerto":
			if r < 50:
				return ContractKind.TIMED_COURIER
			if r < 85:
				return ContractKind.STREET_RECOVERY
			return ContractKind.DISTRICT_PATROL_ESCORT
		&"centro":
			if r < 45:
				return ContractKind.DISTRICT_PATROL_ESCORT
			if r < 80:
				return ContractKind.TIMED_COURIER
			return ContractKind.CLEAN_VEHICLE_DELIVERY
		_:
			if r < 55:
				return ContractKind.TIMED_COURIER
			if r < 85:
				return ContractKind.CLEAN_VEHICLE_DELIVERY
			return ContractKind.DISTRICT_PATROL_ESCORT


## Destino lejano, hacia el lado opuesto de la ciudad. Si cae en el núcleo, la
## bahía o un quiosco sigue alejándose por filas, que siempre salen a tierra.
static func _pick_destination_block(origin: Vector2i, seed_roll: int) -> Vector2i:
	var h := absi((origin.x * 73856093) ^ (origin.y * 19349663) ^ (seed_roll * 83492791))
	var side := Vector2i(1 if origin.x <= MID_COL else -1, 1 if origin.y <= MID_ROW else -1)
	var target := Vector2i(
		clampi(origin.x + side.x * (MIN_BLOCK_SPAN + h % 6), CityConfig.COLS_MIN, CityConfig.COLS_MAX),
		clampi(origin.y + side.y * (2 + (h / 7) % 6), CityConfig.ROWS_MIN, CityConfig.ROWS_MAX))
	while not is_open_block(target):
		target.y += side.y
	return target


## Hasta `count` paradas en las manzanas libres a `reach` pasos, en orden de
## vuelta desde la que marque la semilla. `same_district` no sale del barrio.
static func ring_stops(origin: Vector2i, seed_roll: int, count: int, reach: int,
		same_district: bool) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var zone := CityConfig.neighborhood(origin.x, origin.y)
	for i in RING.size():
		var block: Vector2i = origin + RING[posmod(seed_roll + i, RING.size())] * reach
		if out.size() < count and is_open_block(block) \
				and (not same_district or CityConfig.neighborhood(block.x, block.y) == zone):
			out.append(yard_point(block))
	return out


## Patrulla: tres controles del barrio. Recuperación: ida a por la caja y vuelta
## al origen. Las demás clases van directas a un destino.
static func _stops_for(kind: int, origin: Vector2i, seed_roll: int) -> Array[Vector3]:
	if kind == ContractKind.DISTRICT_PATROL_ESCORT:
		return ring_stops(origin, seed_roll, PATROL_STOPS, PATROL_REACH, true)
	var stops: Array[Vector3] = [yard_point(_pick_destination_block(origin, seed_roll))]
	if kind == ContractKind.STREET_RECOVERY:
		stops.append(yard_point(origin))
	return stops


## Recorrido por calles (Manhattan) desde el origen por todas las paradas.
static func _route_m(from: Vector3, stops: Array[Vector3]) -> float:
	var meters := 0.0
	for stop in stops:
		meters += absf(stop.x - from.x) + absf(stop.z - from.z)
		from = stop
	return meters


static func compute_par_time_s(kind: int, from: Vector3, stops: Array[Vector3]) -> float:
	if kind == ContractKind.STREET_SPRINT:
		return _route_m(from, stops) / SPRINT_MPS + SPRINT_SLACK_S
	return maxf(25.0, _route_m(from, stops) / AVG_CITY_SPEED_MPS + BASE_TIME_SLACK_S) \
		* TIME_FACTOR[kind]


static func generate_contract(district: StringName, origin_pos: Vector3,
		seed_roll: int) -> Dictionary:
	var origin := CityConfig.chunk_at(origin_pos)
	var kind := _pick_kind_for_district(district, seed_roll)
	return _contract(kind, district, yard_point(origin), _stops_for(kind, origin, seed_roll),
		650 + kind * 220)


## Reto de sprint del encuentro: a pie hasta el patio de una manzana vecina.
static func sprint_contract(anchor: Vector3, reward: int, seed_roll: int) -> Dictionary:
	return _contract(ContractKind.STREET_SPRINT, CityConfig.neighborhood_at(anchor), anchor,
		ring_stops(CityConfig.chunk_at(anchor), seed_roll, 1, 1, false), reward)


static func _contract(kind: int, district: StringName, from: Vector3,
		stops: Array[Vector3], base_payout: int) -> Dictionary:
	return {
		"kind": kind,
		"district": district,
		"stops": stops,
		"par_time_s": compute_par_time_s(kind, from, stops),
		"base_payout": base_payout
	}


static func _district_bonus(district: StringName) -> float:
	match district:
		&"centro":
			return 1.25
		&"residencial":
			return 1.10
		&"puerto":
			return 1.05
		&"industrial":
			return 0.95
	return 1.0


## `dispatch_code` son las estrellas de WantedManager: sin búsqueda hay prima.
static func compute_contract_payout(base_payout: int, district: StringName,
		remaining_time_s: float, par_time_s: float, vehicle_health_ratio: float,
		dispatch_code: int) -> int:
	var safe_base := maxi(100, base_payout)
	var safe_par := maxf(1.0, _sanitize_float(par_time_s, 60.0))
	var safe_rem := clampf(_sanitize_float(remaining_time_s, 0.0), 0.0, safe_par)
	var hp := clampf(_sanitize_float(vehicle_health_ratio, 1.0), 0.0, 1.0)
	var time_mult := 1.0 + (safe_rem / safe_par) * MAX_TIME_BONUS_RATIO
	var hp_mult := lerpf(0.45, 1.0, hp)
	var stealth_mult := CLEAN_DISPATCH_BONUS if dispatch_code <= 0 else 1.0
	var total := float(safe_base) * _district_bonus(district) * time_mult * hp_mult * stealth_mult
	return maxi(100, int(round(total)))
