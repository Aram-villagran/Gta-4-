class_name PropDensitySolver
extends RefCounted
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
