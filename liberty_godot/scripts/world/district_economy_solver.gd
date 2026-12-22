class_name DistrictEconomySolver
extends RefCounted
## Distrito y nivel economico de una coordenada, resueltos con aritmetica
## escalar en O(1) y cero asignaciones por consulta (solo int/float/bool).
##
## La rejilla y los umbrales de distrito son los de city_config.gd, que tampoco
## usa autoloads: este modulo se puede consultar desde cualquier builder o
## herramienta headless. La correspondencia es:
##   distrito CENTRO -> nivel ALTO, RESIDENCIAL -> MEDIO,
##   INDUSTRIAL y PUERTO -> BAJO.
## El nivel fija acabado/desgaste de fachada y calzada y el reparto de trafico:
## Corolla manda en 0/1, LS400 en 1/2 y Aston Martin solo en 2.

const CityConfig := preload("res://scripts/world/city_config.gd")

const PITCH := CityConfig.PITCH
const STREET_X0 := CityConfig.STREET_X0
const STREET_Z0 := CityConfig.STREET_Z0
const COLS_MIN := CityConfig.COLS_MIN
const COLS_MAX := CityConfig.COLS_MAX
const ROWS_MIN := CityConfig.ROWS_MIN
const ROWS_MAX := CityConfig.ROWS_MAX

## Distritos (indice escalar, sin Strings en el camino caliente).
const CENTRO := CityConfig.CENTRO
const RESIDENCIAL := CityConfig.RESIDENCIAL
const INDUSTRIAL := CityConfig.INDUSTRIAL
const PUERTO := CityConfig.PUERTO

## Niveles economicos.
const LOW := 0
const MID := 1
const HIGH := 2

## Slots de vehiculo del reparto economico.
const COROLLA := 0
const LS400 := 1
const ASTON := 2

const MODEL_IDS: Array[String] = ["corolla", "ls400", "aston_gt"]


## Columna de rejilla que contiene `x`, recortada al mapa (O(1)).
static func col_at(x: float) -> int:
	return clampi(roundi((x - STREET_X0 - PITCH * 0.5) / PITCH), COLS_MIN, COLS_MAX)


## Fila de rejilla que contiene `z`, recortada al mapa (O(1)).
static func row_at(z: float) -> int:
	return clampi(roundi((z - STREET_Z0 - PITCH * 0.5) / PITCH), ROWS_MIN, ROWS_MAX)


## Distrito de una manzana, con la regla unica de city_config.gd.
static func district_of(col: int, row: int) -> int:
	return CityConfig.district_index(col, row)


## Distrito que contiene un punto del mundo, sin asignar nada.
static func district_at(x: float, z: float) -> int:
	return district_of(col_at(x), row_at(z))


## Nivel economico de un distrito.
static func level_of(district: int) -> int:
	if district == CENTRO:
		return HIGH
	if district == RESIDENCIAL:
		return MID
	return LOW


## Nivel economico que contiene un punto del mundo.
static func level_at(x: float, z: float) -> int:
	return level_of(district_at(x, z))


## Slot de fachada dominante por distrito (0 gastada, 1 media, 2 limpia).
static func facade_slot(district: int) -> int:
	return clampi(level_of(district), 0, 2)


## Multiplicador de altura de los lotes: la periferia crece menos y el centro
## levanta torres. Se aplica sobre el rango base de la manzana.
static func height_factor(level: int) -> float:
	if level == HIGH:
		return 1.18
	if level == MID:
		return 1.0
	return 0.86


## Rugosidad de fachada: el centro usa piedra pulida; el puerto, yeso mate.
static func facade_roughness(level: int) -> float:
	if level == HIGH:
		return 0.46
	if level == MID:
		return 0.62
	return 0.78


## Suciedad/desgaste de fachada en 0..1 (se mezcla en el material del barrio).
static func facade_wear(level: int) -> float:
	if level == HIGH:
		return 0.12
	if level == MID:
		return 0.32
	return 0.58


## Rugosidad de calzada por nivel: asfalto nuevo frente a firme castigado.
static func road_roughness(level: int) -> float:
	if level == HIGH:
		return 0.68
	if level == MID:
		return 0.82
	return 0.9


## Desgaste de calzada en 0..1 (marcas, parches y brillo de lluvia).
static func road_wear(level: int) -> float:
	if level == HIGH:
		return 0.28
	if level == MID:
		return 0.54
	return 0.8


## Acabado de pintura del trafico del distrito (lo consume automotive_shader).
static func finish_factor(level: int) -> float:
	if level == HIGH:
		return 1.0
	if level == MID:
		return 0.82
	return 0.58


## Probabilidad determinista de banda de neon en la fachada.
static func neon_chance(level: int) -> float:
	if level == HIGH:
		return 0.6
	if level == MID:
		return 0.34
	return 0.14


## Altura de la cornisa (0 = sin cornisa) y vuelo del remate por nivel.
static func cornice_height(level: int) -> float:
	if level == HIGH:
		return 0.5
	if level == MID:
		return 0.34
	return 0.22


static func cornice_overhang(level: int) -> float:
	if level == HIGH:
		return 1.08
	if level == MID:
		return 1.05
	return 1.03


## Peso del modelo `slot` dentro del nivel. Suma 1 en los tres niveles.
static func vehicle_weight(level: int, slot: int) -> float:
	if level == LOW:
		if slot == COROLLA:
			return 0.6
		return 0.3 if slot == LS400 else 0.1
	if level == MID:
		if slot == COROLLA:
			return 0.45
		return 0.4 if slot == LS400 else 0.15
	if slot == COROLLA:
		return 0.15
	return 0.45 if slot == LS400 else 0.4


## Slot de vehiculo para un roll en [0,1). Determinista y sin recorrer listas:
## una sola comparacion encadenada. NaN o fuera de rango cae al mas comun.
static func pick_vehicle(level: int, roll: float) -> int:
	if is_nan(roll) or roll < 0.0 or roll >= 1.0:
		return COROLLA if level != HIGH else ASTON
	if level == LOW:
		return COROLLA if roll < 0.6 else (LS400 if roll < 0.9 else ASTON)
	if level == MID:
		return COROLLA if roll < 0.45 else (LS400 if roll < 0.85 else ASTON)
	return COROLLA if roll < 0.15 else (LS400 if roll < 0.6 else ASTON)


## Id canonico del slot (lectura de const: no asigna memoria por consulta).
static func vehicle_id(slot: int) -> String:
	return MODEL_IDS[clampi(slot, COROLLA, ASTON)]


## Fachada con acceso funcional: el centro siempre tiene portal; el puerto casi
## nunca. El hash de manzana es aritmetico, sin RNG ni arrays.
static func has_access(col: int, row: int) -> bool:
	var level := level_of(district_of(col, row))
	var mixed := absi((col * 73856093) ^ (row * 83492791))
	var chance := 62 if level == HIGH else (28 if level == MID else 9)
	return mixed % 100 < chance


## Tipo de acceso para variar el texto del interfono (0 vecinal, 1 comercial).
static func access_kind(col: int, row: int) -> int:
	var level := level_of(district_of(col, row))
	var mixed := absi((row * 19349663) ^ (col * 92723761))
	return 1 if mixed % 100 < (70 if level == HIGH else 40) else 0
