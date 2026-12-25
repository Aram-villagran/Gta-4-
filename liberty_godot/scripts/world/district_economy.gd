extends RefCounted
## Economía de distrito del tráfico de Liberty (Fase 5B, bloque 3).
## Pura y determinista: sin nodos, sin autoloads y sin estado mutable.
##
## Relaciona cada barrio con su mezcla de modelos, el acabado visual de la
## pintura y el factor de alerta policial según el tier/precio del coche:
## - ECONOMY (14.5k-22k), FAMILY (48k) y COMMERCIAL (38k) -> alerta 1.0.
## - EXECUTIVE (65k) -> alerta 1.4.
## - LUXURY (220k) y EXOTIC (310k) -> alerta 1.8.
##
## La mezcla vive en MxFleetIdentity (arquetipos por barrio). Aquí solo se sortea.
## La consumen world_spawner al poblar la ciudad y traffic_respawn cada vez que un
## coche reaparece en otro barrio. Misma roll -> mismo modelo. Los ids heredados
## (sedan, suv, sports, truck, tow...) conservan alerta 1.0 en alert_multiplier.

const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")
const MxFleetIdentity := preload("res://scripts/vehicle/mx_fleet_identity.gd")

const NEIGHBORHOODS: Array[StringName] = [
	&"centro", &"residencial", &"industrial", &"puerto"]


## Modelo canónico para un barrio y un roll en [0,1). Barrio desconocido ->
## centro. Roll fuera de rango (incluido NaN) -> último modelo de la mezcla.
static func pick_model(neighborhood: StringName, roll: float) -> String:
	var mix := models(neighborhood)
	if roll >= 0.0 and roll < 1.0:
		var reached := 0.0
		for entry in mix:
			reached += float(entry[1])
			if roll < reached:
				return String(entry[0])
	return String(mix[-1][0])


## Factor de acabado: 1.0 limpio y brillante. Industrial/puerto lo bajan a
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
## catálogo escalan. Los alias y perfiles heredados (sedan, suv, sports...) se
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


## Mezcla [id, peso] del barrio (suma 1.0). Barrio desconocido -> centro.
static func models(neighborhood: StringName) -> Array:
	return MxFleetIdentity.models(neighborhood)


## Resumen legible para diagnóstico: "centro: hatch_econ 17%, corolla 17%, ...".
static func report() -> String:
	var lines: PackedStringArray = []
	for key in NEIGHBORHOODS:
		var pieces: PackedStringArray = []
		for entry in models(key):
			var percent := int(round(float(entry[1]) * 100.0))
			pieces.append("%s %d%%" % [String(entry[0]), percent])
		lines.append("%s: %s" % [String(key), ", ".join(pieces)])
	return "\n".join(lines)
