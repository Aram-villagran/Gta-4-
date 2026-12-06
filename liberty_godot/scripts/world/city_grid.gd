extends RefCounted
## Única fuente de la cuadrícula de calles del distrito: calles, cruces y
## centros de manzana, calculados con las constantes de district_builder.gd para
## que no haya copias que se desincronicen.

## Cuadrícula del distrito: 4 × 3 manzanas de 36 m con calles de 14 m.
const PITCH := 50.0
const COLS := 4
const ROWS := 3
## Origen de la primera calle; district_builder.gd usa estos mismos valores.
const STREET_X0 := -100.0
const STREET_Z0 := -75.0
## Altura a la que se toman las referencias sobre el asfalto.
const ROAD_Y := 0.5

static var _streets_x: Array[float] = []
static var _streets_z: Array[float] = []
static var _crossings: Array[Vector3] = []


## Coordenadas X de las calles verticales, de oeste a este.
static func streets_x() -> Array[float]:
	if _streets_x.is_empty():
		for i in COLS + 1:
			_streets_x.append(STREET_X0 + float(i) * PITCH)
	return _streets_x


## Coordenadas Z de las calles horizontales, de norte a sur.
static func streets_z() -> Array[float]:
	if _streets_z.is_empty():
		for i in ROWS + 1:
			_streets_z.append(STREET_Z0 + float(i) * PITCH)
	return _streets_z


## Todos los cruces de la cuadrícula, en orden de columna y luego de fila.
static func crossings() -> Array[Vector3]:
	if _crossings.is_empty():
		for x in streets_x():
			for z in streets_z():
				_crossings.append(Vector3(x, ROAD_Y, z))
	return _crossings


## Cruce más cercano a un punto, ignorando la altura.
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


## ¿El punto cae sobre la línea de alguna calle?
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
