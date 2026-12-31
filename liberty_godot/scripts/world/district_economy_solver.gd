class_name DistrictEconomySolver
extends RefCounted
## Sector y nivel económico de una coordenada, sin asignar nada por consulta. El sector
## es el índice de `CorridorMap.Sector`, el mismo orden que `CityConfig.NEIGHBORHOODS`.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")

## Nombres viejos de los índices: solo los lee la tabla de desgaste de
## vehicle_body_damage.gd. Se borran cuando use `CorridorMap.Sector`.
const CENTRO := CorridorMap.Sector.CHIHUAHUA
const RESIDENCIAL := CorridorMap.Sector.CARRETERA
const INDUSTRIAL := CorridorMap.Sector.JUAREZ
const PUERTO := CorridorMap.Sector.EL_PASO

const LOW := 0
const MID := 1
const HIGH := 2
## Nivel de cada sector, en el orden de `CorridorMap.Sector`.
const LEVELS: Array[int] = [MID, LOW, MID, HIGH]


static func district_at(_x: float, z: float) -> int:
	return CorridorMap.sector_at(z)


static func level_of(district: int) -> int:
	return LEVELS[district]


static func level_at(x: float, z: float) -> int:
	return level_of(district_at(x, z))
