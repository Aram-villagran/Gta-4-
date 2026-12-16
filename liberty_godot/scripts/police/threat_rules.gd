extends RefCounted
## Núcleo matemático de la Presión Táctica (Fase 5A). Todo es puro: sin nodos,
## sin escena y sin estado, para poder probarlo con llamadas estáticas.

const STATE_CALM := "CALM"
const STATE_INFRACTION := "INFRACTION"
const STATE_DISRUPTION := "DISRUPTION"
const STATE_HOSTILE := "HOSTILE"
const STATE_LOCKDOWN := "LOCKDOWN"

const MAX_THREAT := 100.0
const MAX_STARS := 6
const MAX_DELTA := 40.0
## Umbral de subida de cada estrella; bajar exige 3,0 menos (histéresis).
const RISE: Array[float] = [0.0, 15.0, 27.5, 40.0, 55.0, 70.0, 90.0]
const FALL_MARGIN := 3.0
## Valor central de cada nivel: el que fija set_stars(n) en la fachada.
const CENTERS: Array[float] = [0.0, 21.25, 33.75, 47.5, 62.5, 80.0, 95.0]

## Agrupación de denuncias del mismo incidente.
const GROUP_WINDOW := 1.0
const GROUP_RADIUS := 20.0
const GROUP_WEIGHT := 0.3

## Decaimiento sin avistamientos: theta + 18, exponencial de 120 s, −18.
const GRACE := 10.0
const DECAY_RATE := 120.0
const DECAY_OFFSET := 18.0
const DECAY_FLOOR := 0.5

## Presupuesto de disparos: como mucho 10 puntos por segundo.
const SHOT_CAP := 10.0
const SHOT_WINDOW := 1.0

## Matar a un policía (solo si lo mata el jugador): el delito más grave.
const POLICE_KILLED_DELTA := 40.0
const CRIME_DELTAS := {
	"civilian_killed": 25.0,
	"police_shot": 30.0,
	"police_injured": 30.0,
	"police_rehit": 8.0,
	"police_killed": POLICE_KILLED_DELTA,
	"vehicle_destroyed": 15.0,
	"vehicle_stolen": 10.0,
	"car_theft": 10.0,
	"run_over": 15.0,
	"shots_fired": 3.0,
	"assault": 8.0,
}
const SHOT_DELTAS := {
	"pistol": 3.0, "shotgun": 4.0, "rifle": 2.0, "sniper": 5.0,
	"rocket": 12.0, "grenade": 10.0, "molotov": 5.0, "gravity": 1.0,
}


static func clamp_threat(value: float) -> float:
	return clampf(value, 0.0, MAX_THREAT)


static func state_for(threat: float) -> String:
	if threat >= 90.0:
		return STATE_LOCKDOWN
	if threat >= 70.0:
		return STATE_HOSTILE
	if threat >= 40.0:
		return STATE_DISRUPTION
	if threat >= 15.0:
		return STATE_INFRACTION
	return STATE_CALM


## Estrellas para un threat: sube por RISE y baja solo 3,0 por debajo.
static func stars_for(threat: float, current: int) -> int:
	var level := clampi(current, 0, MAX_STARS)
	while level < MAX_STARS and threat >= RISE[level + 1]:
		level += 1
	while level > 0 and threat < RISE[level] - FALL_MARGIN:
		level -= 1
	return level


static func center_for(level: int) -> float:
	return CENTERS[clampi(level, 0, MAX_STARS)]


static func crime_delta(crime: String) -> float:
	return float(CRIME_DELTAS.get(crime, 0.0))


static func shot_delta(weapon: String) -> float:
	return float(SHOT_DELTAS.get(weapon, 3.0))


## Golpe de vehículo: E = ½·m·Δv²; por debajo de 15 kJ no es un atropello.
static func impact_delta(mass: float, speed_change: float) -> float:
	var energy := 0.5 * mass * speed_change * speed_change
	if energy < 15000.0:
		return 0.0
	return clampf(8.0 * energy / 100000.0, 0.0, 16.0)


static func mass_delta(mass: float) -> float:
	return clampf(mass / 50.0, 0.0, 8.0)


## Denuncias del mismo incidente: la mayor manda y el resto pesa un 30 %.
static func group(deltas: Array) -> float:
	if deltas.is_empty():
		return 0.0
	var mayor := 0.0
	var suma := 0.0
	for delta in deltas:
		var value := maxf(float(delta), 0.0)
		mayor = maxf(mayor, value)
		suma += value
	return minf(mayor + GROUP_WEIGHT * (suma - mayor), MAX_DELTA)


## Decaimiento analítico cerrado de threat en `dt` segundos sin avistamientos.
static func decay(threat: float, dt: float) -> float:
	var value := (threat + DECAY_OFFSET) * exp(-dt / DECAY_RATE) - DECAY_OFFSET
	return 0.0 if value < DECAY_FLOOR else value
