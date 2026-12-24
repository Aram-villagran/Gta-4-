extends RefCounted
## Arcos de los cuatro contactos: quiénes son, sus tres misiones encadenadas, la
## reputación que las abre y las reglas para avanzar o fallar. Todo es puro, sin
## nodos ni autoloads: contact_mission_director.gd rellena Sense con lo que hace
## el jugador y lleva el resultado al mundo.

const CityConfig := preload("res://scripts/world/city_config.gd")

enum Step { REACH, SPEED, HEAT, CLEAN, RACE }
enum Mode { ANY, FOOT, SWIM, DRIVE }
enum Race { NONE, WON, LOST }

## Reputación tras cada misión del arco: es lo único que se guarda, así que cada
## misión se cobra una vez y el favor del contacto se deduce del último valor.
const REPUTATION: Array[int] = [30, 60, 100]

## Patio suroeste de la manzana, en coordenadas locales: el contacto espera junto
## a la fachada y el vehículo prestado sale de frente a la calle oeste.
const STAND := Vector2(-14.0, 3.8)
const BAY := Vector2(-5.0, 9.0)

## Alcance de lo que hay que tocar a pie o nadando, alcance del resto (en coche o
## de vuelta con el contacto) y desnivel máximo.
const FOOT_REACH := 3.0
const CAR_REACH := 7.0
const MAX_RISE := 6.0
## Con el vehículo prestado hay que frenar en el punto, no solo pasar.
const STOP_KMH := 15.0

const CONTACTS := {
	&"mecanico": {"name": "Nacho Bujías", "job": "Mecánico", "block": Vector2i(2, 6),
		"seed": 5163, "color": Color(1.0, 0.55, 0.15)},
	&"comerciante": {"name": "Doña Lupe", "job": "Comerciante", "block": Vector2i(1, 3),
		"seed": 2210, "color": Color(0.35, 0.95, 0.5)},
	&"muelle": {"name": "Capitán Toño", "job": "Encargado de muelle", "block": Vector2i(7, 2),
		"seed": 7384, "color": Color(0.3, 0.75, 1.0)},
	&"corredor": {"name": "Vale Relámpago", "job": "Corredora nocturna", "block": Vector2i(1, -4),
		"seed": 9025, "color": Color(1.0, 0.3, 0.65)},
}

## Destinos como [columna, fila, x local, z local]. `time` en segundos; `car`,
## vehículo prestado; `wants`, clase que hay que traer; `health`, integridad
## mínima; `clean`, sin búsqueda en ningún momento. En un paso: `any`, paradas en
## cualquier orden; `heat`, Código que deja al cumplirlo; `hoist`, saca del agua.
const MISSIONS := {
	&"mecanico": [
		{"title": "El encargo ejecutivo", "pay": 250, "wants": "ls400", "steps": [
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Nacho",
				"text": "Consigue una berlina ejecutiva y llévala con Nacho",
				"stops": [[2, 6, -15, 8]]}]},
		{"title": "Sin un rayón", "pay": 350, "time": 100.0, "car": "aston_gt",
			"health": 0.85, "steps": [
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Entrega",
				"text": "Entrega el Gran Turismo en Centro sin golpearlo y frena en el punto",
				"stops": [[5, 1, -21, 4]]}]},
		{"title": "Prueba de carretera", "pay": 450, "time": 150.0, "steps": [
			{"kind": Step.SPEED, "kmh": 85.0, "hold": 4.0,
				"text": "Sostén 85 km/h durante 4 s en cualquier coche"},
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Nacho",
				"text": "Vuelve en coche con Nacho y cuéntale cómo jala el motor",
				"stops": [[2, 6, -15, 8]]}]},
	],
	&"comerciante": [
		{"title": "Tres encargos a pie", "pay": 250, "time": 90.0, "steps": [
			{"kind": Step.REACH, "mode": Mode.FOOT, "tag": "Encargo",
				"text": "Entrega los encargos a pie y en orden",
				"stops": [[0, 3, -8, 8], [1, 4, -8, 8], [2, 3, -8, 8]]}]},
		{"title": "La cobranza", "pay": 300, "clean": true, "steps": [
			{"kind": Step.REACH, "mode": Mode.FOOT, "tag": "Cobranza", "crate": true,
				"text": "Recoge a pie la cobranza de la semana",
				"stops": [[4, 4, -8, 8]]},
			{"kind": Step.REACH, "mode": Mode.ANY, "tag": "Doña Lupe",
				"text": "Llévale el dinero a Doña Lupe sin que te fiche la policía",
				"stops": [[1, 3, -15, 8]]}]},
		{"title": "Surtido de mercado", "pay": 450, "time": 170.0, "car": "van_cargo",
			"steps": [
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Reparto", "any": true,
				"text": "Reparte con la furgoneta en el orden que quieras y frena en cada punto",
				"stops": [[-1, 4, -21, 0], [0, 5, -21, 0], [3, 5, -21, 0], [4, 3, -21, 0]]},
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Doña Lupe",
				"text": "Devuélvele la furgoneta a Doña Lupe",
				"stops": [[1, 3, -15, 8]]}]},
	],
	&"muelle": [
		{"title": "Caja a la deriva", "pay": 300, "steps": [
			{"kind": Step.REACH, "mode": Mode.SWIM, "tag": "Caja", "crate": true, "hoist": true,
				"text": "Nada hasta la caja que flota frente al muelle (Espacio: subir)",
				"stops": [[8, 1, 21, -26]]},
			{"kind": Step.REACH, "mode": Mode.ANY, "tag": "Capitán Toño",
				"text": "Lleva la caja con el Capitán Toño",
				"stops": [[7, 2, -15, 8]]}]},
		{"title": "Refacciones sin factura", "pay": 400, "steps": [
			{"kind": Step.REACH, "mode": Mode.FOOT, "tag": "Paquete", "crate": true, "heat": 2,
				"text": "Recoge a pie el paquete de refacciones",
				"stops": [[7, -1, -8, 8]]},
			{"kind": Step.CLEAN, "text": "Te vieron: despista a la policía hasta Código 0"},
			{"kind": Step.REACH, "mode": Mode.ANY, "tag": "Capitán Toño",
				"text": "Entrega el paquete al Capitán Toño",
				"stops": [[7, 2, -15, 8]]}]},
		{"title": "Carga pesada", "pay": 450, "time": 100.0, "car": "truck", "health": 0.5,
			"steps": [
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Bodega",
				"text": "Lleva el camión a la bodega de Industrial y frena en el punto",
				"stops": [[3, 6, -21, 4]]}]},
	],
	&"corredor": [
		{"title": "Vuelta de reconocimiento", "pay": 300, "time": 80.0, "steps": [
			{"kind": Step.REACH, "mode": Mode.DRIVE, "tag": "Control",
				"text": "Pasa en coche por los cinco controles, en orden",
				"stops": [[1, -5, -25, 0], [1, -6, 0, -25], [3, -5, -25, 0],
					[3, -3, -25, 0], [2, -3, 0, 25]]}]},
		{"title": "La nocturna", "pay": 400, "steps": [
			{"kind": Step.RACE, "tag": "Salida",
				"text": "Gana la carrera callejera del Centro: solo se corre de noche",
				"stops": [[1, 1, 25, 25]]}]},
		{"title": "Carnada", "pay": 450, "steps": [
			{"kind": Step.HEAT, "level": 2, "hold": 45.0,
				"text": "Provoca Código 2 o más y aguántalo 45 s en total"},
			{"kind": Step.CLEAN, "text": "Ahora despístalos hasta Código 0"},
			{"kind": Step.REACH, "mode": Mode.ANY, "tag": "Vale",
				"text": "Vuelve con Vale para cobrar",
				"stops": [[1, -4, -15, 8]]}]},
	],
}


## Lo que el director sabe del jugador en cada lectura; se reutiliza siempre.
class Sense:
	var position := Vector3.ZERO
	var on_foot := false
	var swimming := false
	var driving := false
	## Clase canónica del coche que conduce, o "".
	var car_class := ""
	## ¿Conduce el vehículo prestado? ¿Sigue entero y a mano?
	var in_lent_car := false
	var lent_ok := false
	var lent_health := 1.0
	var speed_kmh := 0.0
	var stars := 0
	var race := Race.NONE


# --- Reputación ------------------------------------------------------------

## Misión que toca con esa reputación: 0, 1, 2, o 3 con el arco cerrado.
static func mission_index(reputation: int) -> int:
	var index := 0
	while index < REPUTATION.size() and reputation >= REPUTATION[index]:
		index += 1
	return index


static func is_closed(reputation: int) -> bool:
	return mission_index(reputation) == REPUTATION.size()


## Misión abierta de un contacto, o {} con el arco cerrado.
static func open_mission(id: StringName, reputation: int) -> Dictionary:
	return {} if is_closed(reputation) else MISSIONS[id][mission_index(reputation)]


static func reputation_after(reputation: int) -> int:
	return REPUTATION[mini(mission_index(reputation), REPUTATION.size() - 1)]


## Reputaciones válidas a partir de lo guardado: JSON trae decimales y un fichero
## tocado puede traer cualquier cosa, así que cada valor baja a su peldaño.
static func sanitize(saved) -> Dictionary:
	var out := {}
	for id: StringName in CONTACTS:
		var raw = saved.get(String(id), 0) if saved is Dictionary else 0
		var index := mission_index(int(raw)) if raw is int or raw is float else 0
		out[id] = REPUTATION[index - 1] if index > 0 else 0
	return out


# --- Sitios ----------------------------------------------------------------

## Punto del mundo de un destino, a ras de agua, de asfalto o de acera.
static func place(stop: Array) -> Vector3:
	var at := CityConfig.block_center(stop[0], stop[1]) + Vector3(stop[2], 0.0, stop[3])
	if not CityConfig.over_water(at) and not CityConfig.on_street(at, CityConfig.STREET_WIDTH * 0.5):
		at.y = CityConfig.SIDEWALK_HEIGHT
	return at


static func yard(id: StringName, local: Vector2) -> Vector3:
	var block: Vector2i = CONTACTS[id]["block"]
	return CityConfig.block_center(block.x, block.y) \
		+ Vector3(local.x, CityConfig.SIDEWALK_HEIGHT, local.y)


# --- Reglas ----------------------------------------------------------------

## Índice de la parada alcanzada, o -1. Sin `any` solo cuenta la primera.
static func reached(mission: Dictionary, step: Dictionary, sense: Sense,
		pending: Array[Vector3]) -> int:
	if step["kind"] != Step.REACH or not _travels(mission, step["mode"], sense):
		return -1
	var by_hand: bool = step["mode"] == Mode.FOOT or step["mode"] == Mode.SWIM
	var reach := FOOT_REACH if by_hand else CAR_REACH
	# Nadando no cuenta el desnivel: quien se hunde sigue bajo la caja.
	var rise := INF if step["mode"] == Mode.SWIM else MAX_RISE
	for i in pending.size() if step.has("any") else mini(pending.size(), 1):
		var gap := pending[i] - sense.position
		if absf(gap.y) < rise and gap.x * gap.x + gap.z * gap.z <= reach * reach:
			return i
	return -1


## ¿Viaja como pide el paso: a pie, nadando o en el coche que toca?
static func _travels(mission: Dictionary, mode: int, sense: Sense) -> bool:
	match mode:
		Mode.FOOT:
			return sense.on_foot and not sense.swimming
		Mode.SWIM:
			return sense.swimming
		Mode.DRIVE:
			if mission.has("car"):
				return sense.in_lent_car and sense.speed_kmh <= STOP_KMH
			return sense.driving and sense.car_class == mission.get("wants", sense.car_class)
	return sense.on_foot or sense.driving


## Segundos acumulados de un paso de aguante. La velocidad debe ser seguida; el
## Código suma aunque baje un momento.
static func hold(step: Dictionary, sense: Sense, seconds: float, delta: float) -> float:
	match int(step["kind"]):
		Step.SPEED:
			return seconds + delta if sense.driving and sense.speed_kmh >= step["kmh"] else 0.0
		Step.HEAT:
			return seconds + delta if sense.stars >= step["level"] else seconds
	return 0.0


static func is_done(step: Dictionary, sense: Sense, seconds: float, left: int) -> bool:
	match int(step["kind"]):
		Step.REACH:
			return left == 0
		Step.CLEAN:
			return sense.stars == 0
		Step.RACE:
			return sense.race == Race.WON
	return seconds >= step["hold"]


## Motivo por el que la misión se pierde ahora mismo, o "" si sigue en pie.
static func failure(mission: Dictionary, sense: Sense, time_left: float) -> String:
	if mission.has("time") and time_left <= 0.0:
		return "se acabó el tiempo"
	if mission.has("clean") and sense.stars > 0:
		return "la policía te fichó"
	if mission.has("car") and not sense.lent_ok:
		return "perdiste el vehículo"
	if mission.has("health") and sense.lent_health < mission["health"]:
		return "el vehículo quedó dañado"
	if sense.race == Race.LOST:
		return "perdiste la carrera"
	return ""
