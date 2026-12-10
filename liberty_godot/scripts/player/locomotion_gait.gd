extends RefCounted
## Marcha del protagonista en funciones puras, sin estado ni asignaciones:
## zancada continua del paseo al esprint, hueco mínimo entre pasos, silencio
## tras aterrizar, giro de la malla según rapidez y apoyo, y asentamiento de la
## inclinación al detenerse. La usan PlayerController (giro), PlayerAudio
## (pasos por distancia), LocomotionFX (pasos por apoyo del pie) y el
## AnimationDriver (inclinación). No toca la pose de brazos: con UNARMED el rig
## sigue con su postura natural.

## Rapidez del paseo y del esprint (WALK_SPEED y SPRINT_SPEED del controlador).
const RAPIDEZ_PASEO := 1.84
const RAPIDEZ_ESPRINT := 9.0
## Metros entre pasos: la zancada crece sin saltos del paseo a la carrera.
const ZANCADA_PASEO := 1.8
const ZANCADA_CARRERA := 2.5
const ZANCADA_AGACHADO := 1.3
## Hueco mínimo entre dos apoyos: una fracción del periodo esperado, con topes
## que nunca alcanzan el periodo real de un paso (evita dobles al pasear).
const HUECO_FRACCION := 0.25
const HUECO_MIN := 0.12
const HUECO_MAX := 0.2
## Tras tocar suelo los pies callan un instante: el aterrizaje ya suena.
const SILENCIO_ATERRIZAJE := 0.15
## Menos tiempo en el aire es un tropiezo del suelo (escalón, bache), no un salto.
const AIRE_MINIMO := 0.1
## Giro de la malla hacia la marcha (1/s): pivota rápido al pasear, traza curvas
## amplias a la carrera y en el aire apenas corrige el rumbo.
const GIRO_PASEO := 14.0
const GIRO_CARRERA := 8.0
const GIRO_AIRE := 3.0
## Vuelta a plomo de la inclinación (1/s): quieto en el suelo se asienta rápido,
## en marcha acompaña y en el aire conserva el gesto del salto.
const ASIENTO_QUIETO := 14.0
const ASIENTO_MARCHA := 8.0
const ASIENTO_AIRE := 4.0
const UMBRAL_QUIETO := 1.0


## Metros entre pasos para una rapidez dada (continua y creciente).
static func zancada(rapidez: float, agachado: bool) -> float:
	if agachado:
		return ZANCADA_AGACHADO
	return lerpf(ZANCADA_PASEO, ZANCADA_CARRERA,
		smoothstep(RAPIDEZ_PASEO, RAPIDEZ_ESPRINT, rapidez))


## Pasos por segundo: crece con la rapidez y sin saltos.
static func cadencia(rapidez: float, agachado: bool) -> float:
	if rapidez <= 0.0:
		return 0.0
	return rapidez / zancada(rapidez, agachado)


## Segundos mínimos entre dos pasos detectados en los huesos del pie.
static func hueco_paso(rapidez: float) -> float:
	if rapidez <= 0.01:
		return HUECO_MAX
	return clampf(HUECO_FRACCION / cadencia(rapidez, false), HUECO_MIN, HUECO_MAX)


## Silencio de los pies al aterrizar tras `aire` segundos sin apoyo.
static func silencio_tras_aire(aire: float) -> float:
	return SILENCIO_ATERRIZAJE if aire >= AIRE_MINIMO else 0.0


## Velocidad de giro de la malla (1/s) según la rapidez y el apoyo.
static func giro(rapidez: float, en_suelo: bool) -> float:
	if not en_suelo:
		return GIRO_AIRE
	var t := clampf((rapidez - RAPIDEZ_PASEO) / (RAPIDEZ_ESPRINT - RAPIDEZ_PASEO), 0.0, 1.0)
	return lerpf(GIRO_PASEO, GIRO_CARRERA, t)


## Ritmo (1/s) con el que la inclinación y el balanceo vuelven a su objetivo.
static func asentamiento(rapidez: float, en_suelo: bool) -> float:
	if not en_suelo:
		return ASIENTO_AIRE
	return ASIENTO_QUIETO if rapidez < UMBRAL_QUIETO else ASIENTO_MARCHA
