class_name StreetContractSolver
extends RefCounted
## Contratos callejeros: clase, paradas, tiempo par y pago. Cálculo puro y
## determinista por (sector, origen, semilla). Las paradas salen de las manzanas
## reales de city_blocks.gd. Se consulta al ofrecer o cobrar un contrato, nunca
## por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const CityBlocks := preload("res://scripts/corridor/city_blocks.gd")

enum ContractKind {
	TIMED_COURIER = 0,
	CLEAN_VEHICLE_DELIVERY = 1,
	DISTRICT_PATROL_ESCORT = 2,
	STREET_RECOVERY = 3,
	STREET_SPRINT = 4  # solo lo lanza el encuentro del reto de sprint
}

## Parada de una manzana: banqueta sur, junto a la esquina, donde prop_layout.gd no
## pone muebles. Medida desde la esquina del lote.
const SPOT_INSET := 4.0
const SPOT_OUT := 1.6
## La carretera no tiene manzanas: una parada cada tanto en el llano, pasada la cuneta.
const ROADSIDE_X := 24.0
const ROADSIDE_STEP := 250
## Zonas con obra propia junto a la carretera: parador y caseta.
const ROADSIDE_BUSY: Array[Vector2] = [Vector2(470.0, 740.0), Vector2(1900.0, 2100.0)]
## Un punto de contratos por sector: la parada más cercana a cada uno de estos sitios.
const BOARD_NEAR: Array[Vector3] = [
	Vector3(180.0, 0.0, 5490.0), Vector3(24.0, 0.0, 750.0),
	Vector3(80.0, 0.0, -4010.0), Vector3(80.0, 0.0, -5160.0)]
const PATROL_STOPS := 3
## Distancias mínima y máxima (m) a las paradas de cada clase.
const PATROL_RANGE := Vector2(120.0, 700.0)
const DELIVERY_RANGE := Vector2(500.0, 2500.0)
const SPRINT_RANGE := Vector2(60.0, 400.0)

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


static var _spots: Array[Vector3] = []
static var _boards: Array[Vector3] = []


## Paradas libres de todo el corredor. Se calculan una vez y son de solo lectura.
static func spots() -> Array[Vector3]:
	if _spots.is_empty():
		for block: Dictionary in CityBlocks.all():
			if block["sides"] & CityBlocks.S and not block["reserved"]:
				var corner: Vector2 = (block["lot"] as Rect2).end
				_spots.append(Vector3(
					corner.x - SPOT_INSET, CorridorMap.CURB, corner.y + SPOT_OUT))
		for z in range(int(CorridorMap.Z_JUAREZ) + ROADSIDE_STEP,
				int(CorridorMap.Z_CHIHUAHUA), ROADSIDE_STEP):
			if not ROADSIDE_BUSY.any(func(zone: Vector2) -> bool: return z > zone.x and z < zone.y):
				_spots.append(Vector3(ROADSIDE_X, 0.0, z))
		for place: Vector3 in BOARD_NEAR:
			var best := _spots[0]
			for spot: Vector3 in _spots:
				if spot.distance_squared_to(place) < best.distance_squared_to(place):
					best = spot
			_boards.append(best)
			_spots.erase(best)
	return _spots


## Puntos de contratos, en el orden de CityConfig.NEIGHBORHOODS.
static func board_spots() -> Array[Vector3]:
	spots()
	return _boards


## Hasta `count` paradas entre `reach.x` y `reach.y` metros, en orden de vuelta
## desde la que marque la semilla. `same_sector` no sale del sector.
static func ring_stops(origin: Vector3, seed_roll: int, count: int, reach: Vector2,
		same_sector: bool) -> Array[Vector3]:
	var near: Array[Vector3] = []
	var sector := CorridorMap.sector_at(origin.z)
	for spot: Vector3 in spots():
		var gap := spot.distance_to(origin)
		if gap >= reach.x and gap <= reach.y \
				and (not same_sector or CorridorMap.sector_at(spot.z) == sector):
			near.append(spot)
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2(a.z - origin.z, a.x - origin.x) < atan2(b.z - origin.z, b.x - origin.x))
	var out: Array[Vector3] = []
	for i in mini(count, near.size()):
		out.append(near[posmod(seed_roll + i, near.size())])
	return out


static func _pick_kind_for_district(district: StringName, roll: int) -> int:
	var r := posmod(roll, 100)
	match district:
		&"carretera":
			if r < 45:
				return ContractKind.CLEAN_VEHICLE_DELIVERY
			if r < 80:
				return ContractKind.STREET_RECOVERY
			return ContractKind.TIMED_COURIER
		&"juarez":
			if r < 50:
				return ContractKind.TIMED_COURIER
			if r < 85:
				return ContractKind.STREET_RECOVERY
			return ContractKind.DISTRICT_PATROL_ESCORT
		&"chihuahua":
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


## Patrulla: tres controles del sector. Recuperación: ida a por la caja y vuelta
## al origen. Las demás clases van directas a un destino.
static func _stops_for(kind: int, origin: Vector3, seed_roll: int) -> Array[Vector3]:
	if kind == ContractKind.DISTRICT_PATROL_ESCORT:
		return ring_stops(origin, seed_roll, PATROL_STOPS, PATROL_RANGE, true)
	var stops := ring_stops(origin, seed_roll, 1, DELIVERY_RANGE, false)
	if kind == ContractKind.STREET_RECOVERY:
		stops.append(origin)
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
	var kind := _pick_kind_for_district(district, seed_roll)
	return _contract(kind, district, origin_pos, _stops_for(kind, origin_pos, seed_roll),
		180 + kind * 60)


## Reto de sprint del encuentro: a pie hasta una parada cercana.
static func sprint_contract(anchor: Vector3, reward: int, seed_roll: int) -> Dictionary:
	return _contract(ContractKind.STREET_SPRINT, CityConfig.neighborhood_at(anchor), anchor,
		ring_stops(anchor, seed_roll, 1, SPRINT_RANGE, false), reward)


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
		&"el_paso":
			return 1.25
		&"chihuahua":
			return 1.10
		&"juarez":
			return 1.05
		&"carretera":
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
