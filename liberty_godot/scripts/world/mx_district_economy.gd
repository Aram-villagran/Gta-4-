extends RefCounted
## Precios por barrio. Manda el barrio donde está el local, no el del jugador, así
## que un comercio nuevo cobra lo de su manzana sin más cambios. El mismo cálculo da
## el precio anunciado y el cobrado.

const CityConfig := preload("res://scripts/world/city_config.gd")

const FACTOR: Dictionary[StringName, float] = {
	&"chihuahua": 1.0, &"carretera": 0.90, &"juarez": 0.95, &"el_paso": 1.30}
## Rebaja extra por giro: el taller es más barato donde se arma y se desarma, y la comida
## donde paran los traileros.
const WORKSHOP: Dictionary[StringName, float] = {&"juarez": 0.85, &"carretera": 0.90}
const FOOD: Dictionary[StringName, float] = {&"carretera": 0.90, &"juarez": 0.90}

## Lo que paga el deshuesadero por un coche entero y limpio, en el orden de
## MxFleetIdentity.Archetype. En la escala de los demás golpes: el 24/7 da 250-450.
const CHOP_VALUE: Array[int] = [230, 370, 480, 590, 300]
const HOT_PLATE := 0.45
## Parte que se cobra por un coche sin salud: solo la chatarra.
const WORN_FLOOR := 0.25


static func price_at(base: int, shop: Vector3, discount: Dictionary = {}) -> int:
	var hood := CityConfig.neighborhood_at(shop)
	return roundi(base * FACTOR[hood] * float(discount.get(hood, 1.0)))


static func chop_payout(archetype: int, health_ratio: float, hot_plate: bool) -> int:
	var worn := lerpf(WORN_FLOOR, 1.0, clampf(health_ratio, 0.0, 1.0))
	return roundi(CHOP_VALUE[archetype] * worn * (HOT_PLATE if hot_plate else 1.0))
