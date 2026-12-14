class_name NpcVarietySolver
extends RefCounted
## Variedad determinista de complexión, zancada y paleta de peatones (Slice 11).
##
## Aritmética escalar O(1) sobre (SEED, seed_id): sin RandomNumberGenerator ni
## estado. Se consulta una sola vez al nacer o reciclar un peatón; el resultado
## se guarda como escalares en el propio peatón y nunca se recalcula por frame.
## El distrito llega como StringName (el de CityConfig.neighborhood) y se
## traduce al índice entero de DistrictEconomySolver con una comparación.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")

## Primos de mezcla del hash.
const PRIME_ID := 73856093
const PRIME_SALT := 19349663
const HASH_RESOLUTION := 1000000

## Canales (salt) de cada rasgo.
const SALT_TORSO := 1
const SALT_LEGS := 2
const SALT_STRIDE := 3
const SALT_PALETTE := 4

## Anchura del torso: base, variación y extra de los barrios de trabajo físico.
const TORSO_MIN := 0.90
const TORSO_SPAN := 0.24
const TORSO_WORK_BONUS := 0.04
## Anchura de las piernas.
const LEG_MIN := 0.92
const LEG_SPAN := 0.16
## Cadencia de la zancada; el centro camina con algo más de prisa.
const STRIDE_MIN := 0.92
const STRIDE_SPAN := 0.18
const STRIDE_CENTRO_BONUS := 0.04
## Paletas de ropa: el slot del distrito desplazado -1, 0 o +1.
const PALETTE_SHIFTS := 3
const PALETTE_SLOTS := 4


## Hash determinista en [0, 1) de un canal de un peatón.
static func hash01(seed_id: int, salt: int) -> float:
	var h: int = CityConfig.SEED ^ (seed_id * PRIME_ID) ^ (salt * PRIME_SALT)
	return float(absi(h) % HASH_RESOLUTION) / float(HASH_RESOLUTION)


## Índice de DistrictEconomySolver de un barrio de CityConfig.neighborhood.
static func district_id(district: StringName) -> int:
	if district == &"residencial":
		return Economy.RESIDENCIAL
	if district == &"industrial":
		return Economy.INDUSTRIAL
	if district == &"puerto":
		return Economy.PUERTO
	return Economy.CENTRO


## Barrio (StringName) de un índice de DistrictEconomySolver.
static func district_name(district: int) -> StringName:
	if district == Economy.RESIDENCIAL:
		return &"residencial"
	if district == Economy.INDUSTRIAL:
		return &"industrial"
	if district == Economy.PUERTO:
		return &"puerto"
	return &"centro"


## Escala XZ del torso (complexión).
static func torso_scale_xz(seed_id: int, district: StringName) -> float:
	var scale: float = TORSO_MIN + TORSO_SPAN * hash01(seed_id, SALT_TORSO)
	if district == &"industrial" or district == &"puerto":
		scale += TORSO_WORK_BONUS
	return scale


## Escala XZ de las piernas.
static func leg_scale_xz(seed_id: int) -> float:
	return LEG_MIN + LEG_SPAN * hash01(seed_id, SALT_LEGS)


## Multiplicador de la cadencia de paso.
static func stride_scale(seed_id: int, district: StringName) -> float:
	var scale: float = STRIDE_MIN + STRIDE_SPAN * hash01(seed_id, SALT_STRIDE)
	if district == &"centro":
		scale += STRIDE_CENTRO_BONUS
	return scale


## Paleta de ropa en [0, PALETTE_SLOTS): la del distrito con desvío de ±1.
static func palette_slot(seed_id: int, district: StringName) -> int:
	var shift: int = int(floorf(hash01(seed_id, SALT_PALETTE) * float(PALETTE_SHIFTS))) - 1
	var slot: int = Economy.facade_slot(district_id(district)) + shift
	return clampi(slot, 0, PALETTE_SLOTS - 1)
