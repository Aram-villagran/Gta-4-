extends RefCounted
## Consultas del mundo que usan el tráfico, los peatones, la policía y la
## economía. Los datos viven en corridor_map.gd: aquí un «chunk» es una celda de
## 250 m del corredor y un «barrio» es uno de sus cuatro sectores.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")

const SEED := 20261205
## Altura a la que se colocan los coches sobre la calzada.
const ROAD_Y := 0.5
const SIDEWALK_HEIGHT := CorridorMap.CURB
const CELL := CorridorMap.CELL
const COLS_MIN := CorridorMap.COL_MIN
const COLS_MAX := CorridorMap.COL_MAX
const ROWS_MIN := CorridorMap.ROW_MIN
const ROWS_MAX := CorridorMap.ROW_MAX

## Mismo orden que CorridorMap.Sector.
const NEIGHBORHOODS: Array[StringName] = [
	&"chihuahua", &"carretera", &"juarez", &"el_paso"]

#region Provisional: rejilla vieja, se borra con los scripts que aún la usan.
const PITCH := 50.0
const BLOCK_SIZE := 36.0
const STREET_WIDTH := 14.0
const STREET_X0 := -100.0
const STREET_Z0 := -75.0
const CORE_COL_MIN := 0
const CORE_COL_MAX := 3
const CORE_ROW_MIN := 0
const CORE_ROW_MAX := 2
const DETAIL_RADIUS := 5
const DETAIL_KEEP := 1.5
const LOW_RADIUS := 8
const CENTRO := 0
const RESIDENCIAL := 1
const INDUSTRIAL := 2
const PUERTO := 3
const PUERTO_COL_MIN := 7
const INDUSTRIAL_ROW_MIN := 6
const RESIDENCIAL_COL_MAX := -4
const RESIDENCIAL_ROW_MAX := -4
const HARBOR_MIN_X := 296.0
const HARBOR_WATER_X := 330.0
const HARBOR_MAX_X := 470.0
const HARBOR_HALF_Z := 110.0


static func streets_x() -> Array[float]:
	return []


static func streets_z() -> Array[float]:
	return []


static func crossings() -> Array[Vector3]:
	return []


static func nearest_crossing(position3: Vector3) -> Vector3:
	return position3


static func is_harbor(_col: int, _row: int) -> bool:
	return false


static func is_core(_col: int, _row: int) -> bool:
	return false
#endregion


## True si el punto cae sobre alguna calzada, con una holgura en metros.
static func on_street(position3: Vector3, tolerance: float = 0.5) -> bool:
	var flat := Vector2(position3.x, position3.z)
	for road in CorridorMap.ROADS:
		if CorridorMap.road_rect(road, tolerance).has_point(flat):
			return true
	return false


## Centro de una celda, a ras de suelo.
static func block_center(col: int, row: int) -> Vector3:
	return Vector3((col + 0.5) * CELL, 0.0, (row + 0.5) * CELL)


## Celda que contiene una posición; fuera del mapa devuelve la del borde.
static func chunk_at(position3: Vector3) -> Vector2i:
	return Vector2i(
		clampi(floori(position3.x / CELL), COLS_MIN, COLS_MAX),
		clampi(floori(position3.z / CELL), ROWS_MIN, ROWS_MAX))


static func in_bounds(col: int, row: int) -> bool:
	return col >= COLS_MIN and col <= COLS_MAX and row >= ROWS_MIN and row <= ROWS_MAX


## True si el punto está dentro del corredor, sin recortar al borde.
static func inside_map(position3: Vector3) -> bool:
	return in_bounds(floori(position3.x / CELL), floori(position3.z / CELL))


## True si bajo el punto hay agua. Los tableros de los puentes no cuentan.
static func over_water(position3: Vector3, margin: float = 0.0) -> bool:
	if CorridorMap.water_at(position3.x, position3.z, margin) < 0:
		return false
	return not on_bridge(position3)


## True si el punto cae sobre el tablero de un puente internacional.
static func on_bridge(position3: Vector3) -> bool:
	var flat := Vector2(position3.x, position3.z)
	for road in CorridorMap.ROADS:
		if road[4] == CorridorMap.Road.PUENTE and CorridorMap.road_rect(road).has_point(flat):
			return true
	return false


## Sector de una celda, según la coordenada de su centro.
static func district_index(_col: int, row: int) -> int:
	return CorridorMap.sector_at((row + 0.5) * CELL)


static func neighborhood(col: int, row: int) -> StringName:
	return NEIGHBORHOODS[district_index(col, row)]


static func neighborhood_at(position3: Vector3) -> StringName:
	return NEIGHBORHOODS[CorridorMap.sector_at(position3.z)]


## Semilla estable de una celda: el mismo sitio siempre sale igual.
static func chunk_seed(col: int, row: int) -> int:
	return absi(SEED ^ (col * 73856093) ^ (row * 83492791))


## Número repetible entre 0 y 1 para la variante `index` de una celda.
static func chunk_value(col: int, row: int, index: int) -> float:
	var mixed := SEED ^ (col * 19349663) ^ (row * 92723761) \
		^ (index * 2654435761)
	return float(absi(mixed) % 100000) / 100000.0
