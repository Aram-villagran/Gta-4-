extends RefCounted
## Bordes reales de fachada de los dos solares de cada manzana del núcleo.
##
## Las cotas salen de BuildingVarietySolver (LOT_OFFSETS ± footprint / 2), así
## que letreros, locales, marquesinas y el club se apoyan en el edificio que de
## verdad se levanta, sea cual sea la variante del solar. Todo es aritmética
## escalar O(1) sin estado: se consulta al construir, nunca por frame.

const Building := preload("res://scripts/world/building_variety_solver.gd")
const CityGrid := preload("res://scripts/world/city_grid.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")

## El solar 0 asoma a las calles -X/-Z; el solar 1, a las calles +X/+Z.
const LOT_LOW := 0
const LOT_HIGH := 1
## Bordillo: borde exterior de la acera, en coordenadas locales de manzana.
const CURB := CityConfig.BLOCK_SIZE * 0.5
## Línea de aparición de peatones, paralela al bordillo: a medio camino entre
## las farolas (LAMP_INSET, 17,2 m) y el bordillo menos su margen (17,8 m). Con
## el radio del peatón (0,35 m) queda fuera de la cara máxima del solar 0 (17 m).
const CURB_MARGIN := 0.2
const SIDEWALK_LINE := (ChunkBuilder.LAMP_INSET + CURB - CURB_MARGIN) * 0.5

## Manzana del Club The Triangle y su muro (ancho, alto, grosor). El muro se
## apoya por detrás en la cara de calle (-Z) del solar 0 de esa manzana.
const CLUB_COL := 2
const CLUB_ROW := 1
const CLUB_WALL := Vector3(12.0, 7.0, 1.0)
## Cotas medidas desde el frente de calle del muro (positivo = hacia la calle).
const CLUB_DOOR_OUT := -0.05
const CLUB_ENTRANCE_OUT := -0.1
const CLUB_EGG_OUT := 0.05
const CLUB_NEON_OUT := 0.08
## La puerta de servicio camuflada va hacia el extremo este del muro.
const CLUB_EGG_SHIFT_X := 5.0


## Cota local de la cara de calle del solar `lot`: en X si on_x, si no en Z.
static func face(col: int, row: int, lot: int, on_x: bool) -> float:
	var offset: Vector3 = Building.LOT_OFFSETS[lot]
	var size: Vector2 = Building.footprint(col, row, lot)
	var side: float = -1.0 if lot == LOT_LOW else 1.0
	if on_x:
		return offset.x + side * size.x * 0.5
	return offset.z + side * size.y * 0.5


## Manzana (col, row) que contiene el punto, por división entera de la rejilla.
static func cell_of(point: Vector3) -> Vector2i:
	return Vector2i(int(floorf((point.x - CityGrid.STREET_X0) / CityGrid.PITCH)),
		int(floorf((point.z - CityGrid.STREET_Z0) / CityGrid.PITCH)))


## Lleva el ancla contra la cara de calle de su solar sin tocar la coordenada a
## lo largo de la fachada. contact: distancia del ancla a la fachada, hacia la
## calle; reach: lo que el módulo sobresale del ancla hacia la calle, para que
## nunca pase del bordillo. La cara es la del lado de la manzana más cercano.
static func snap(anchor: Vector3, contact: float, reach: float) -> Vector3:
	var cell := cell_of(anchor)
	var center := CityGrid.block_center(cell.x, cell.y)
	var local := anchor - center
	var on_x := absf(local.x) > absf(local.z)
	var side := signf(local.x if on_x else local.z)
	var lot := LOT_HIGH if side > 0.0 else LOT_LOW
	var normal := face(cell.x, cell.y, lot, on_x) + side * contact
	normal = side * minf(absf(normal), CURB - reach)
	var snapped := anchor
	if on_x:
		snapped.x = center.x + normal
	else:
		snapped.z = center.z + normal
	return snapped


## Frente de calle (cara -Z) del muro del club, en coordenadas de mundo.
static func club_front_z() -> float:
	var center := CityGrid.block_center(CLUB_COL, CLUB_ROW)
	return center.z + face(CLUB_COL, CLUB_ROW, LOT_LOW, false) - CLUB_WALL.z


## Centro del muro del club con su base a la altura base_y.
static func club_wall_center(base_y: float) -> Vector3:
	var center := CityGrid.block_center(CLUB_COL, CLUB_ROW)
	return Vector3(center.x, base_y + CLUB_WALL.y * 0.5,
		club_front_z() + CLUB_WALL.z * 0.5)


## Punto a `out` metros del frente del muro (hacia la calle), desplazado en X.
static func club_point(out: float, shift_x: float, y: float) -> Vector3:
	var center := CityGrid.block_center(CLUB_COL, CLUB_ROW)
	return Vector3(center.x + shift_x, y, club_front_z() - out)


## Entrada del club a ras de acera: ancla de ClubEntrance y de ClubTacon.
static func club_entrance() -> Vector3:
	return club_point(CLUB_ENTRANCE_OUT, 0.0, CityConfig.SIDEWALK_HEIGHT)
