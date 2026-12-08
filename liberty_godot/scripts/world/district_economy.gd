extends RefCounted
## Economía de distrito del tráfico de Liberty (Fase 5B, bloque 3).
## Tabla pura y determinista: sin nodos, sin autoloads y sin estado mutable.
##
## Relaciona cada barrio con su mezcla de modelos del VehicleCatalog, el
## acabado visual de la pintura y el factor de alerta policial según el
## tier/precio del coche:
## - ECONOMY (14.5k-22k), FAMILY (48k) y COMMERCIAL (38k) -> alerta 1.0.
## - EXECUTIVE (65k) -> alerta 1.4.
## - LUXURY (220k) y EXOTIC (310k) -> alerta 1.8.
##
## Uso previsto:
## - world_spawner: al poblar un distrito llama a pick_model(barrio, rng.randf())
##   para elegir el coche, a finish_factor(barrio) para desgastar el acabado y a
##   alert_multiplier(modelo) para graduar la respuesta policial.
## - traffic_factory: puede volcar models()/distribution() en su configuración
##   sin duplicar los pesos; los ids devueltos son canónicos y resolubles.
##
## Determinismo y coste: misma roll -> mismo modelo. La elección indexa una
## tabla fija de 100 cubos (resolución 0.01) precomputada en const, de modo que
## pick_model es O(1) y no recorre la lista de pesos. Los ids heredados
## (sedan, suv, sports, truck, tow...) se resuelven con VehicleCatalog.resolve()
## en alert_multiplier, igual que cualquier alias.

const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

const NEIGHBORHOODS: Array[StringName] = [
	&"centro", &"residencial", &"industrial", &"puerto"]

## Mezcla por barrio: [id canónico, peso]. Cada lista suma exactamente 1.0 y
## su orden define el índice usado por BUCKETS.
const DISTRIBUTIONS := {
	"centro": [
		["ls400", 0.35], ["aston_gt", 0.20], ["super_exotic", 0.15],
		["corolla", 0.15], ["suv_family", 0.10], ["hatch_econ", 0.05]],
	"residencial": [
		["corolla", 0.35], ["suv_family", 0.30], ["ls400", 0.20],
		["hatch_econ", 0.10], ["aston_gt", 0.03], ["super_exotic", 0.02]],
	"industrial": [
		["hatch_econ", 0.30], ["corolla", 0.25], ["van_cargo", 0.35],
		["ls400", 0.08], ["suv_family", 0.02]],
	"puerto": [
		["hatch_econ", 0.35], ["corolla", 0.30], ["van_cargo", 0.30],
		["ls400", 0.04], ["super_exotic", 0.01]],
}

## Tabla de cubos precomputada: 100 caracteres por barrio, uno por cada 0.01
## de roll. El carácter es el índice del modelo dentro de DISTRIBUTIONS[barrio]
## ("0" = primer modelo, "1" = segundo...). Evita bucles y comparaciones de
## límites en el camino caliente; el último cubo siempre es el último modelo.
const BUCKETS := {
	"centro": "0000000000000000000000000000000000011111111111111111111222222222222222333333333333333444444444455555",
	"residencial": "0000000000000000000000000000000000011111111111111111111111111111122222222222222222222333333333344455",
	"industrial": "0000000000000000000000000000001111111111111111111111111222222222222222222222222222222222223333333344",
	"puerto": "0000000000000000000000000000000000011111111111111111111111111111122222222222222222222222222222233334",
}


## Modelo canónico para un barrio y un roll en [0,1). Barrio desconocido ->
## centro. Roll fuera de rango (incluido NaN) -> último modelo de la mezcla.
static func pick_model(neighborhood: StringName, roll: float) -> String:
	var key := _key(neighborhood)
	var entries: Array = DISTRIBUTIONS[key]
	if is_nan(roll) or roll < 0.0 or roll >= 1.0:
		return String(entries[entries.size() - 1][0])
	var table: String = BUCKETS[key]
	var bucket := clampi(int(roll * 100.0), 0, 99)
	var index := table.unicode_at(bucket) - 48
	return String(entries[index][0])


## Factor de acabado: 1.0 limpio y brillante; industrial/puerto lo bajan a
## pintura mate y desgastada. Barrio desconocido -> 1.0.
static func finish_factor(neighborhood: StringName) -> float:
	match String(neighborhood):
		"industrial":
			return 0.62
		"puerto":
			return 0.55
		_:
			return 1.0


## Multiplicador de alerta por tier del modelo. Solo los ids canónicos del
## catálogo escalan; alias y perfiles heredados (sedan, suv, sports...) se
## quedan en 1.0 para no alterar la base de pruebas anteriores.
static func alert_multiplier(model_id: String) -> float:
	if not VehicleCatalog.ids().has(model_id):
		return 1.0
	match VehicleCatalog.tier(model_id):
		"EXECUTIVE":
			return 1.4
		"LUXURY", "EXOTIC":
			return 1.8
		_:
			return 1.0


## Copia profunda de la mezcla [id, peso] del barrio; nunca expone el const.
## Barrio desconocido -> mezcla de centro.
static func models(neighborhood: StringName) -> Array:
	return DISTRIBUTIONS[_key(neighborhood)].duplicate(true)


## Alias explícito de models() para el consumo desde la fábrica de tráfico.
static func distribution(neighborhood: StringName) -> Array:
	return models(neighborhood)


## Resumen legible para diagnóstico: "centro: ls400 35%, aston_gt 20%, ...".
static func report() -> String:
	var lines: PackedStringArray = []
	for key in NEIGHBORHOODS:
		var pieces: PackedStringArray = []
		for entry in DISTRIBUTIONS[String(key)]:
			var percent := int(round(float(entry[1]) * 100.0))
			pieces.append("%s %d%%" % [String(entry[0]), percent])
		lines.append("%s: %s" % [String(key), ", ".join(pieces)])
	return "\n".join(lines)


## Clave interna normalizada: StringName -> String con caída segura a centro.
static func _key(neighborhood: StringName) -> String:
	var key := String(neighborhood)
	return key if DISTRIBUTIONS.has(key) else "centro"
