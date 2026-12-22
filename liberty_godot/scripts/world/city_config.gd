extends RefCounted
## Geometría de la ciudad grande: la rejilla de 20 × 20 manzanas que rodea el
## distrito original, sus barrios y las funciones deterministas con las que se
## reconstruye cada manzana. El núcleo (4 × 3) lo sigue construyendo
## district_builder.gd; todo lo demás lo levanta el streaming por chunks.

const PITCH := 50.0
const BLOCK_SIZE := 36.0
const STREET_WIDTH := 14.0
const STREET_X0 := -100.0
const STREET_Z0 := -75.0
const ROAD_Y := 0.5
const SIDEWALK_HEIGHT := 0.18
const SEED := 20261205

## Límites de manzana de la ciudad completa, en índices con signo.
const COLS_MIN := -8
const COLS_MAX := 11
const ROWS_MIN := -9
const ROWS_MAX := 10

## Manzanas que construye district_builder.gd y que el streaming no toca.
const CORE_COL_MIN := 0
const CORE_COL_MAX := 3
const CORE_ROW_MIN := 0
const CORE_ROW_MAX := 2

## Radios de streaming en manzanas. El detalle completo llega a 250 m; el
## segundo anillo fusionado cubre hasta el fondo de la cámara lejana (400 m).
const DETAIL_RADIUS := 5.0
const DETAIL_KEEP := 1.5
const LOW_RADIUS := 8.0

## Barrios, indexados por el resultado de district_index().
const NEIGHBORHOODS: Array[StringName] = [
	&"centro", &"residencial", &"industrial", &"puerto"]
const CENTRO := 0
const RESIDENCIAL := 1
const INDUSTRIAL := 2
const PUERTO := 3
## Umbrales de barrio en índices de manzana: única definición del proyecto.
const PUERTO_COL_MIN := 7
const INDUSTRIAL_ROW_MIN := 6
const RESIDENCIAL_COL_MAX := -4
const RESIDENCIAL_ROW_MAX := -4

## Bahía del puerto (x 296..470, z ±110, ver harbor_water.gd): una manzana que
## la toque no se construye ni se fusiona, y el suelo de extensión la respeta.
const HARBOR_MIN_X := 296.0
## Borde oeste de la lámina de agua: el muelle (x 296..330) sigue siendo tierra.
const HARBOR_WATER_X := 330.0
const HARBOR_MAX_X := 470.0
const HARBOR_HALF_Z := 110.0


## Coordenadas X de todas las calles verticales, de oeste a este.
static func streets_x() -> Array[float]:
	var out: Array[float] = []
	for i in range(COLS_MIN, COLS_MAX + 2):
		out.append(STREET_X0 + float(i) * PITCH)
	return out


## Coordenadas Z de todas las calles horizontales, de norte a sur.
static func streets_z() -> Array[float]:
	var out: Array[float] = []
	for i in range(ROWS_MIN, ROWS_MAX + 2):
		out.append(STREET_Z0 + float(i) * PITCH)
	return out


## Todos los cruces de la ciudad, en orden de columna y luego de fila.
static func crossings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in streets_x():
		for z in streets_z():
			out.append(Vector3(x, ROAD_Y, z))
	return out


static func nearest_crossing(position3: Vector3) -> Vector3:
	var flat := Vector3(position3.x, ROAD_Y, position3.z)
	var best := Vector3.ZERO
	var best_dist := INF
	for point in crossings():
		var dist := point.distance_to(flat)
		if dist < best_dist:
			best_dist = dist
			best = point
	return best


static func on_street(position3: Vector3, tolerance: float = 0.5) -> bool:
	for x in streets_x():
		if absf(position3.x - x) <= tolerance:
			return true
	for z in streets_z():
		if absf(position3.z - z) <= tolerance:
			return true
	return false


## Centro de la manzana (col, row), al nivel del suelo.
static func block_center(col: int, row: int) -> Vector3:
	return Vector3(
		STREET_X0 + PITCH * 0.5 + float(col) * PITCH,
		0.0,
		STREET_Z0 + PITCH * 0.5 + float(row) * PITCH)


## Manzana que contiene un punto, ya limitada a los bordes de la ciudad.
static func chunk_at(position3: Vector3) -> Vector2i:
	var col := roundi((position3.x - STREET_X0 - PITCH * 0.5) / PITCH)
	var row := roundi((position3.z - STREET_Z0 - PITCH * 0.5) / PITCH)
	return Vector2i(
		clampi(col, COLS_MIN, COLS_MAX),
		clampi(row, ROWS_MIN, ROWS_MAX))


static func in_bounds(col: int, row: int) -> bool:
	return col >= COLS_MIN and col <= COLS_MAX \
		and row >= ROWS_MIN and row <= ROWS_MAX


## ¿El punto cae dentro de la ciudad? A diferencia de chunk_at, no recorta.
static func inside_map(position3: Vector3) -> bool:
	return in_bounds(
		roundi((position3.x - STREET_X0 - PITCH * 0.5) / PITCH),
		roundi((position3.z - STREET_Z0 - PITCH * 0.5) / PITCH))


## ¿La manzana toca la lámina de agua o el muelle del puerto?
static func is_harbor(col: int, row: int) -> bool:
	var center := block_center(col, row)
	var half := BLOCK_SIZE * 0.5
	return center.x + half >= HARBOR_MIN_X and center.x - half <= HARBOR_MAX_X and absf(center.z) - half <= HARBOR_HALF_Z


## ¿El punto cae sobre la lámina de agua (sin colisión ni suelo)? El muelle,
## al oeste de HARBOR_WATER_X, sigue siendo tierra firme.
static func over_water(position3: Vector3, margin: float = 0.0) -> bool:
	return position3.x >= HARBOR_WATER_X - margin \
		and position3.x <= HARBOR_MAX_X + margin \
		and absf(position3.z) <= HARBOR_HALF_Z + margin


static func is_core(col: int, row: int) -> bool:
	return col >= CORE_COL_MIN and col <= CORE_COL_MAX \
		and row >= CORE_ROW_MIN and row <= CORE_ROW_MAX


## Barrio de una manzana. Los bordes este y sur son la cara portuaria e
## industrial; el oeste y el norte, vivienda; el resto, centro comercial.
static func district_index(col: int, row: int) -> int:
	if col >= PUERTO_COL_MIN:
		return PUERTO
	if row >= INDUSTRIAL_ROW_MIN:
		return INDUSTRIAL
	if col <= RESIDENCIAL_COL_MAX or row <= RESIDENCIAL_ROW_MAX:
		return RESIDENCIAL
	return CENTRO


static func neighborhood(col: int, row: int) -> StringName:
	return NEIGHBORHOODS[district_index(col, row)]


## Barrio que contiene un punto del mundo (jugador, peatón o vehículo), en O(1).
static func neighborhood_at(position3: Vector3) -> StringName:
	var block := chunk_at(position3)
	return neighborhood(block.x, block.y)


## Semilla del generador de una manzana: misma (SEED, col, row), misma ciudad.
static func chunk_seed(col: int, row: int) -> int:
	return absi(SEED ^ (col * 73856093) ^ (row * 83492791))


## Valor determinista 0..1 para un detalle de la manzana, sin consumir el
## generador: así el anillo lejano repite exactamente las alturas del cercano.
static func chunk_value(col: int, row: int, index: int) -> float:
	var mixed := SEED ^ (col * 19349663) ^ (row * 92723761) \
		^ (index * 2654435761)
	return float(absi(mixed) % 100000) / 100000.0


## Rectángulo del suelo de asfalto que cubre toda la ciudad: [tamaño, centro].
static func ground_rect() -> Array[Vector3]:
	var width := float(COLS_MAX - COLS_MIN + 1) * PITCH + 20.0
	var depth := float(ROWS_MAX - ROWS_MIN + 1) * PITCH + 20.0
	var center_x := STREET_X0 + (float(COLS_MIN) + float(COLS_MAX + 1)) * 0.5 * PITCH
	var center_z := STREET_Z0 + (float(ROWS_MIN) + float(ROWS_MAX + 1)) * 0.5 * PITCH
	return [Vector3(width, 0.4, depth), Vector3(center_x, 0.0, center_z)]
