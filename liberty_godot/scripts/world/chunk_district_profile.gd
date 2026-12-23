extends RefCounted
## Perfil por barrio de las manzanas exteriores: arquetipo, pisos y mobiliario.
## Traduce CityConfig.neighborhood_at() al nivel que entienden
## BuildingVarietySolver y PropDensitySolver. Aritmética O(1) sin estado: se
## consulta al levantar una manzana, nunca por frame. La planta de los solares
## no cambia, así que facade_anchors.gd sigue siendo válido.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const Props := preload("res://scripts/world/prop_density_solver.gd")

## Nivel de los solve_*: 0 naves, 1 vivienda y comercio bajo, 2 torres.
const TIERS := {&"centro": 2, &"residencial": 1, &"industrial": 0, &"puerto": 0}
## Metros por piso: las naves del puerto son las más altas de techo.
const FLOOR_HEIGHT := {
	&"centro": 3.0, &"residencial": 3.0, &"industrial": 4.4, &"puerto": 5.4}
## Desfase de semilla para que los dos solares no repitan arquetipo.
const LOT_SALT := 7919
## Lucernario corrido de las naves: fracción de la planta.
const WAREHOUSE_ROOFTOP := 0.72

## Área de las dos franjas libres de acera que reparten el presupuesto (m²).
const STRIP_AREA := 108.0
## El puerto comparte nivel con la industria y acumula más mercancía.
const HARBOR_EXTRA_SLOTS := 2
## Huecos libres (x, z) en las franjas sur y norte, lejos de los solares, las
## farolas, el hidrante y los bancos y cajas fijos de block_furniture.gd.
const SLOTS: Array[Vector2] = [
	Vector2(2.5, 16.2), Vector2(-1.0, -16.4), Vector2(6.5, 16.2),
	Vector2(3.0, -16.4), Vector2(10.5, 16.2), Vector2(12.5, -16.4)]


static func district(col: int, row: int) -> StringName:
	return CityConfig.neighborhood_at(CityConfig.block_center(col, row))


static func archetype(col: int, row: int, lot: int) -> int:
	return Building.solve_archetype(CityConfig.SEED + lot * LOT_SALT, col, row,
		TIERS[district(col, row)])


## Pisos del solar. El solar 1 es un anexo: nunca supera al principal.
static func floors(col: int, row: int, lot: int) -> int:
	var own := Building.solve_floors(CityConfig.SEED + lot * LOT_SALT, col, row,
		archetype(col, row, lot))
	return own if lot == 0 else mini(own, floors(col, row, 0))


static func height(col: int, row: int, lot: int) -> float:
	return float(floors(col, row, lot)) * float(FLOOR_HEIGHT[district(col, row)])


static func is_warehouse(col: int, row: int, lot: int) -> bool:
	return archetype(col, row, lot) == Building.Archetype.INDUSTRIAL_WAREHOUSE


static func rooftop_scale(col: int, row: int, lot: int) -> float:
	return WAREHOUSE_ROOFTOP if is_warehouse(col, row, lot) \
		else Building.rooftop_scale(col, row, lot)


static func has_neon(col: int, row: int, lot: int, b_height: float) -> bool:
	return not is_warehouse(col, row, lot) and Building.has_neon(col, row, lot, b_height)


## Huecos de SLOTS que usa la manzana según la densidad de su barrio.
static func slot_count(col: int, row: int) -> int:
	var name := district(col, row)
	var extra := HARBOR_EXTRA_SLOTS if name == &"puerto" else 0
	return mini(SLOTS.size(), Props.solve_density_budget(TIERS[name], STRIP_AREA) + extra)


## PropKind del hueco. STREETLIGHT significa hueco libre: las dos farolas de
## esquina de chunk_builder.gd ya alumbran la manzana.
static func slot_kind(col: int, row: int, slot: int) -> int:
	var rows := CityConfig.ROWS_MAX - CityConfig.ROWS_MIN + 1
	var block_id := (col - CityConfig.COLS_MIN) * rows + row - CityConfig.ROWS_MIN
	return Props.solve_prop_kind(CityConfig.SEED, block_id, slot, TIERS[district(col, row)])
