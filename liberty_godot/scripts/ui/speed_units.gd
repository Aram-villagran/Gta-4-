extends RefCounted
## Unidades del velocímetro: km/h en México y mph al norte del límite
## internacional. Funciones puras, sin estado que se quede atorado al regresar.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const KMH_TO_MPH := 0.621371


static func uses_mph(z: float) -> bool:
	return z < CorridorMap.Z_BORDER


static func value(kmh: float, z: float) -> float:
	return kmh * KMH_TO_MPH if uses_mph(z) else kmh


static func text(kmh: float, z: float) -> String:
	return "%d %s" % [roundi(value(kmh, z)), "mph" if uses_mph(z) else "km/h"]
