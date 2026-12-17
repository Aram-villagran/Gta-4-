class_name PropDensitySolver
extends RefCounted


enum PropKind {
STREETLIGHT,
TRASH_BIN,
BENCH,
BOLLARD,
PLANTER,
CRATE_STACK
}

const PROP_KIND_COUNT := 6

## Densidad determinista del mobiliario de cada manzana (Slice 11): bancos,
## grupos de cajas y lado del hidrante.
##
## Aritmética escalar O(1) sobre (SEED, col, row): sin RandomNumberGenerator,
## sin estado y sin asignaciones. Se consulta al instanciar la manzana (arranque
## o streaming), nunca por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")

## Primos de mezcla del hash.
const PRIME_COL := 83492791
const PRIME_ROW := 2971215073
const PRIME_SALT := 2654435761
const HASH_RESOLUTION := 1000000

## Canales (salt) de cada decisión.
const SALT_BENCH := 1
const SALT_CRATE := 2
const SALT_HYDRANT := 3

## Umbral del segundo banco en barrios ricos y del primero en los medios.
const BENCH_HIGH_SECOND := 0.45
const BENCH_MID_FIRST := 0.50
## Grupos de cajas en puerto e industria: de 1 a 3 (2,99 evita llegar a 4).
const CRATE_MIN := 1
const CRATE_SPAN := 2.99
## Una acera por lado de la manzana: 0 norte, 1 este, 2 sur, 3 oeste.
const HYDRANT_SIDES := 4


## Hash determinista en [0, 1) de un canal de una manzana.
static func hash01(col: int, row: int, salt: int) -> float:
	var h: int = CityConfig.SEED ^ (col * PRIME_COL) ^ (row * PRIME_ROW) \
		^ (salt * PRIME_SALT)
	return float(absi(h) % HASH_RESOLUTION) / float(HASH_RESOLUTION)


## Bancos de la manzana según el nivel económico: 0..2.
static func bench_count(col: int, row: int) -> int:
	var level: int = Economy.level_of(Economy.district_of(col, row))
	var roll: float = hash01(col, row, SALT_BENCH)
	if level == Economy.HIGH:
		return 1 + int(roll > BENCH_HIGH_SECOND)
	if level == Economy.MID:
		return int(roll > BENCH_MID_FIRST)
	return 0


## Grupos de cajas: solo en puerto e industria (1..3), 0 en el resto.
static func crate_cluster_count(col: int, row: int) -> int:
	var district: int = Economy.district_of(col, row)
	if district != Economy.PUERTO and district != Economy.INDUSTRIAL:
		return 0
	return CRATE_MIN + int(hash01(col, row, SALT_CRATE) * CRATE_SPAN)


## Lado de la manzana que lleva el hidrante: 0..3.
static func hydrant_side(col: int, row: int) -> int:
	return int(floorf(hash01(col, row, SALT_HYDRANT) * float(HYDRANT_SIDES)))

## Helpers solve_* (API adicional determinista por semilla, tier y celda).
static func _hash_block(seed_val: int, block_id: int) -> int:
	var h := seed_val ^ (block_id * 2654435761)
	h = (h ^ (h >> 16)) * 2246822507
	h = h ^ (h >> 13)
	return abs(h)

static func solve_density_budget(district_tier: int, block_area_m2: float) -> int:
	var tier := clampi(district_tier, 0, 2)
	var area := maxf(0.0, block_area_m2)
	var per_100m2 := 2.0
	if tier == 1:
		per_100m2 = 3.5
	elif tier == 2:
		per_100m2 = 5.0
	return clampi(int(round(area * 0.01 * per_100m2)), 1, 64)

static func solve_prop_kind(seed_val: int, block_id: int, slot_index: int, district_tier: int) -> int:
	var tier := clampi(district_tier, 0, 2)
	var h := _hash_block(seed_val + slot_index * 97, block_id)
	var roll := h % 100
	if tier == 0:
		if roll < 45:
			return PropKind.CRATE_STACK
		if roll < 75:
			return PropKind.STREETLIGHT
		return PropKind.TRASH_BIN
	elif tier == 1:
		if roll < 30:
			return PropKind.STREETLIGHT
		if roll < 55:
			return PropKind.BENCH
		if roll < 80:
			return PropKind.TRASH_BIN
		return PropKind.BOLLARD
	else:
		if roll < 30:
			return PropKind.PLANTER
		if roll < 60:
			return PropKind.STREETLIGHT
		if roll < 80:
			return PropKind.BOLLARD
		return PropKind.BENCH
