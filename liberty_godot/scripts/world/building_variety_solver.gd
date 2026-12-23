class_name BuildingVarietySolver
extends RefCounted


enum Archetype {
COMMERCIAL_LOW,
COMMERCIAL_MID,
RESIDENTIAL_LOW,
RESIDENTIAL_HIGH,
INDUSTRIAL_WAREHOUSE,
CIVIC_PLAZA
}

const ARCHETYPE_COUNT := 6
const PALETTE_COUNT := 8

## Variedad determinista de los dos solares de cada manzana (Slice 11).
##
## Todo es aritmética escalar O(1) sobre (SEED, col, row, solar): sin
## RandomNumberGenerator, sin estado y sin asignaciones. Fuera del núcleo
## la altura sale de chunk_district_profile.gd, que usa los solve_* de abajo. El
## detalle y el anillo lejano leen el mismo valor, así que el relevo de LOD no
## cambia la silueta. Se consulta solo al construir o al levantar un chunk, nunca por frame.
##
## Invariantes geométricos (manzana de 36 m, farolas a LAMP_INSET = 17,2 m):
##   solar 0 en (-7, 0, -7): ancho <= 20, fondo <= 16 -> x en [-17, 3], z en [-15, 1]
##   solar 1 en (9, 0, 8):   ancho <= 14, fondo <= 12 -> x en [2, 16],  z en [2, 14]
## Ninguno invade la acera exterior ni la farola, y no se solapan entre sí.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")

## Primos de mezcla del hash (mismos que chunk_value para col/row).
const PRIME_COL := 19349663
const PRIME_ROW := 92723761
const PRIME_INDEX := 2654435761
## Resolución del hash normalizado a [0, 1).
const HASH_RESOLUTION := 1000000
## Cada solar reserva 8 canales de hash a partir del 10 (0..9 son de chunk_value).
const INDEX_BASE := 10
const INDEX_STRIDE := 8

## Canales (salt) de cada propiedad del solar.
const SALT_WIDTH := 0
const SALT_DEPTH := 1
const SALT_HEIGHT := 2
const SALT_ROOFTOP := 3
const SALT_NEON := 4
const SALT_FACADE := 5
## Color de la banda de neón y si enciende luz (núcleo de district_builder).
const SALT_NEON_COLOR := 6
const SALT_NEON_LIGHT := 7

## Esquina de cada solar respecto al centro de la manzana (invariante).
const LOT_OFFSETS: Array[Vector3] = [Vector3(-7.0, 0.0, -7.0), Vector3(9.0, 0.0, 8.0)]

## Planta mínima y variación por solar (ancho x, fondo z) en metros.
const LOT0_MIN := Vector2(16.0, 13.0)
const LOT0_SPAN := Vector2(4.0, 3.0)
const LOT1_MIN := Vector2(10.0, 9.0)
const LOT1_SPAN := Vector2(4.0, 3.0)
## El solar 1 es un anexo: más bajo que la torre principal.
const ANNEX_HEIGHT_RATIO := 0.62

## Rango de alturas base por distrito (antes del factor económico).
const HEIGHT_CENTRO := Vector2(12.0, 30.0)
const HEIGHT_RESIDENCIAL := Vector2(6.0, 15.0)
const HEIGHT_INDUSTRIAL := Vector2(5.0, 11.0)
const HEIGHT_PUERTO := Vector2(6.0, 14.0)

## Volumen técnico de azotea: fracción de la planta del edificio.
const ROOFTOP_MIN := 0.28
const ROOFTOP_SPAN := 0.16
## La banda de neón va a 3,4 m sobre la acera: por debajo de esto no cabe.
const NEON_MIN_HEIGHT := 6.5
## Umbrales del desvío de paleta: arriba sube un escalón, abajo baja uno.
const FACADE_UP := 0.68
const FACADE_DOWN := 0.24
const FACADE_SLOTS := 3


## Hash determinista en [0, 1) de un canal de un solar.
static func hash01(col: int, row: int, lot_index: int, salt: int) -> float:
	var idx: int = INDEX_BASE + lot_index * INDEX_STRIDE + salt
	var h: int = CityConfig.SEED ^ (col * PRIME_COL) ^ (row * PRIME_ROW) \
		^ (idx * PRIME_INDEX)
	return float(absi(h) % HASH_RESOLUTION) / float(HASH_RESOLUTION)


## Planta del solar: x = ancho, y = fondo (eje z del mundo).
static func footprint(col: int, row: int, lot: int) -> Vector2:
	var base: Vector2 = LOT0_MIN if lot == 0 else LOT1_MIN
	var span: Vector2 = LOT0_SPAN if lot == 0 else LOT1_SPAN
	return Vector2(base.x + span.x * hash01(col, row, lot, SALT_WIDTH),
		base.y + span.y * hash01(col, row, lot, SALT_DEPTH))


## Rango de alturas base de un distrito de DistrictEconomySolver.
static func height_range(district: int) -> Vector2:
	if district == Economy.RESIDENCIAL:
		return HEIGHT_RESIDENCIAL
	if district == Economy.INDUSTRIAL:
		return HEIGHT_INDUSTRIAL
	if district == Economy.PUERTO:
		return HEIGHT_PUERTO
	return HEIGHT_CENTRO


## Altura del edificio en metros (sin la acera).
static func height(col: int, row: int, lot: int) -> float:
	var district: int = Economy.district_of(col, row)
	var span: Vector2 = height_range(district)
	var factor: float = Economy.height_factor(Economy.level_of(district))
	var ratio: float = 1.0 if lot == 0 else ANNEX_HEIGHT_RATIO
	return lerpf(span.x, span.y, hash01(col, row, lot, SALT_HEIGHT)) * factor * ratio


## Fracción de la planta que ocupa el volumen técnico de la azotea.
static func rooftop_scale(col: int, row: int, lot: int) -> float:
	return ROOFTOP_MIN + ROOFTOP_SPAN * hash01(col, row, lot, SALT_ROOFTOP)


## Banda de neón en la fachada: solo en edificios donde cabe y según el nivel.
static func has_neon(col: int, row: int, lot: int, b_height: float) -> bool:
	if b_height <= NEON_MIN_HEIGHT:
		return false
	var level: int = Economy.level_of(Economy.district_of(col, row))
	return hash01(col, row, lot, SALT_NEON) < Economy.neon_chance(level)


## Slot de fachada (0 gastada, 1 media, 2 limpia): el del distrito con desvío.
static func facade_slot(col: int, row: int, lot: int) -> int:
	var r: float = hash01(col, row, lot, SALT_FACADE)
	var shift: int = 1 if r > FACADE_UP else (-1 if r < FACADE_DOWN else 0)
	var slot: int = Economy.facade_slot(Economy.district_of(col, row)) + shift
	return clampi(slot, 0, FACADE_SLOTS - 1)

## Helpers solve_* (API adicional determinista por semilla, tier y celda).
static func _hash_int(seed_val: int, x: int, z: int) -> int:
	var h := seed_val ^ (x * 374761393) ^ (z * 668265263)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return abs(h)

static func solve_archetype(seed_val: int, grid_x: int, grid_z: int, district_tier: int) -> int:
	var tier := clampi(district_tier, 0, 2)
	var h := _hash_int(seed_val, grid_x, grid_z)
	var roll := h % 100
	if tier == 0:
		if roll < 50:
			return Archetype.INDUSTRIAL_WAREHOUSE
		if roll < 85:
			return Archetype.RESIDENTIAL_LOW
		return Archetype.COMMERCIAL_LOW
	elif tier == 1:
		if roll < 40:
			return Archetype.RESIDENTIAL_LOW
		if roll < 75:
			return Archetype.COMMERCIAL_LOW
		if roll < 92:
			return Archetype.COMMERCIAL_MID
		return Archetype.CIVIC_PLAZA
	else:
		if roll < 45:
			return Archetype.COMMERCIAL_MID
		if roll < 80:
			return Archetype.RESIDENTIAL_HIGH
		return Archetype.CIVIC_PLAZA

static func solve_floors(seed_val: int, grid_x: int, grid_z: int, archetype: int) -> int:
	var h := _hash_int(seed_val + 17, grid_x, grid_z)
	match archetype:
		Archetype.INDUSTRIAL_WAREHOUSE:
			return 1 + (h % 2)
		Archetype.RESIDENTIAL_LOW:
			return 1 + (h % 3)
		Archetype.COMMERCIAL_LOW:
			return 2 + (h % 3)
		Archetype.COMMERCIAL_MID:
			return 4 + (h % 6)
		Archetype.RESIDENTIAL_HIGH:
			return 6 + (h % 10)
		Archetype.CIVIC_PLAZA:
			return 1 + (h % 2)
	return 1

static func solve_palette_index(seed_val: int, grid_x: int, grid_z: int) -> int:
	return _hash_int(seed_val + 53, grid_x, grid_z) % PALETTE_COUNT
