extends RefCounted
## Daño real por colisión vehicular a partir del delta-v entre ticks de física.
## Ignora roces leves (< 5 m/s ~ 18 km/h), escala el daño por encima del umbral
## y aplica un cooldown por vehículo para que un roce continuo de varios ticks
## no acumule daño infinito. Sin class_name ni preloads: se instancia con
## preload("res://scripts/vehicle/crash_damage.gd").new().

## Cambio de velocidad mínimo (m/s) para que un impacto cuente como choque.
const MIN_DELTA_V := 5.0
## Salud perdida por cada m/s de delta-v por encima del umbral.
const DAMAGE_PER_MPS := 4.0
## Tope por impacto: un pico irreal del solver no resta salud absurda.
const MAX_DAMAGE := 250.0
## Ventana mínima (s) entre dos impactos contabilizados en este vehículo.
const IMPACT_COOLDOWN := 0.25

## Delta-v (m/s) del último impacto contabilizado por step().
var last_delta_v := 0.0
## El mismo cambio de velocidad con su dirección, en ejes del mundo.
var last_change := Vector3.ZERO
var _prev_velocity := Vector3.ZERO
var _seeded := false
var _cooldown := 0.0


## Daño para un delta-v dado: 0 en roces, proporcional al exceso en choques.
## 12 m/s ~ 28 de daño (moderado), 35 m/s ~ 120 (destruye o deja crítico).
static func damage_for(delta_v: float) -> float:
	if delta_v <= MIN_DELTA_V:
		return 0.0
	return minf((delta_v - MIN_DELTA_V) * DAMAGE_PER_MPS, MAX_DAMAGE)


## Re-basa la velocidad en el próximo muestreo: recolocar el coche (reciclado
## de tráfico), congelarlo en la burbuja de física o instanciarlo no debe
## leerse como un choque.
func reset() -> void:
	_seeded = false
	_cooldown = 0.0


## Avanza un tick de física y devuelve el daño aplicable en este tick (0 si el
## delta-v es un roce, si toca re-basar o si sigue activo el cooldown).
func step(velocity: Vector3, delta: float) -> float:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if not _seeded:
		_prev_velocity = velocity
		_seeded = true
		return 0.0
	var change := velocity - _prev_velocity
	var delta_v: float = change.length()
	_prev_velocity = velocity
	var damage := damage_for(delta_v)
	if damage <= 0.0 or _cooldown > 0.0:
		return 0.0
	_cooldown = IMPACT_COOLDOWN
	last_delta_v = delta_v
	last_change = change
	return damage
