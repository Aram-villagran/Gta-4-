extends RefCounted
## Identidad de la flota: cinco arquetipos mexicanos, los modelos del catálogo que
## los encarnan y su reparto por barrio. Es la única fuente de la mezcla de tráfico:
## DistrictEconomy.pick_model() la recorre para elegir cada coche.

const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

enum Archetype { COMPACT, PICKUP, EXECUTIVE, COUPE, VAN }

const LABELS: Array[String] = ["Norteño B13 Urbano", "Serrana Doble Cabina",
	"Regio V6 Ejecutivo", "Coupé Tacón GT", "Ruta Carga Urbana"]
## Modelos canónicos de cada arquetipo y su parte dentro de él (cada fila suma 1).
const MODELS: Array[Dictionary] = [
	{"hatch_econ": 0.5, "corolla": 0.5},
	{"suv_family": 1.0},
	{"ls400": 1.0},
	{"aston_gt": 0.6, "super_exotic": 0.4},
	{"van_cargo": 1.0},
]
## Porcentaje de cada arquetipo por barrio de CityConfig, en el orden del enum.
const MIX := {
	&"chihuahua": [34, 8, 34, 14, 10],
	&"el_paso": [44, 16, 24, 10, 6],
	&"carretera": [20, 42, 5, 3, 30],
	&"juarez": [20, 38, 5, 7, 30],
}


## Mezcla [id canónico, peso] de un barrio: suma 1.0. Clave desconocida -> chihuahua.
static func models(neighborhood: StringName) -> Array:
	var out := []
	var shares: Array = MIX.get(neighborhood, MIX[&"chihuahua"])
	for archetype in MODELS.size():
		for id in MODELS[archetype]:
			out.append([id, float(shares[archetype]) * 0.01 * float(MODELS[archetype][id])])
	return out


## Arquetipo de una clase o alias de vehículo, o -1 si no es de la calle.
static func archetype_of(vehicle_class: String) -> int:
	var id := VehicleCatalog.resolve(vehicle_class)
	for archetype in MODELS.size():
		if MODELS[archetype].has(id):
			return archetype
	return -1


## Nombre que ve el jugador, o "" si el vehículo no declara clase (sedán propio).
static func label_of(vehicle: Node) -> String:
	var archetype := archetype_of(str(vehicle.get(&"vehicle_class")))
	return LABELS[archetype] if archetype >= 0 else ""
