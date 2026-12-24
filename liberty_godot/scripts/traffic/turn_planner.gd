extends RefCounted
## Adelanta la decisión del próximo cruce para que la direccional avise antes de
## girar: guarda en el coche (_next_waypoint) lo que _pick_random_waypoint() usará al
## llegar. Es la misma TrafficAI.pick_waypoint(), con su propia semilla por posición,
## así que ni cambia el reparto de giros ni gasta números de la secuencia global.
## Cada cruce se decide una sola vez (_next_crossing): si no, el coche que arranca
## despacio volvería a parar en mitad del cruce y acabaría girando hacia otro lado.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
## Lo que un coche circula, como poco, antes de volver a parar en un cruce (s).
const MIN_DRIVE_TIME := 3.0
## A esta distancia del cruce el coche ya decide por dónde seguirá. Menos de media
## manzana: pick_waypoint() arranca así en el cruce que viene, no en el anterior.
const PLAN_DISTANCE := 24.0


## Una vez por tick; solo reserva memoria y sortea al llegar a la zona de un cruce.
## Congelado en la burbuja de física (`kinematic`) el coche no para en los cruces
## intermedios: allí decide únicamente al acercarse a su destino.
static func update(car, kinematic: bool) -> void:
	var pos: Vector3 = car.global_position
	var crossing: Vector3 = car._target_waypoint if kinematic else _nearest_crossing(pos)
	var gap := Vector3(crossing.x - pos.x, 0.0, crossing.z - pos.z)
	if maxf(absf(gap.x), absf(gap.z)) > PLAN_DISTANCE or car._state == "panic":
		car._next_crossing = Vector3.INF
		car._next_waypoint = Vector3.INF
	elif crossing != car._next_crossing:
		car._next_waypoint = Vector3.INF
		if (kinematic or car._state_timer > MIN_DRIVE_TIME) \
				and gap.dot(-car.global_transform.basis.z) > 0.0:
			var next := TrafficAI.pick_waypoint(pos)
			# En el borde de la rejilla el sorteo puede dar este mismo cruce, y el coche
			# le daría vueltas sin salir: se repite en el tick siguiente, desde otra posición.
			if maxf(absf(next.x - crossing.x), absf(next.z - crossing.z)) > PLAN_DISTANCE:
				car._next_crossing = crossing
				car._next_waypoint = next


## Cruce de la rejilla más próximo, sin recorrerlos todos ni reservar memoria.
static func _nearest_crossing(pos: Vector3) -> Vector3:
	return Vector3(
		snappedf(pos.x - CityConfig.STREET_X0, CityConfig.PITCH) + CityConfig.STREET_X0,
		CityConfig.ROAD_Y,
		snappedf(pos.z - CityConfig.STREET_Z0, CityConfig.PITCH) + CityConfig.STREET_Z0)
