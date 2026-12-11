extends RefCounted
## Búsqueda continua: calor H en [0, 5] que acumula la severidad de cada
## incidente y solo se enfría (dH/dt = -lambda H) sin línea de vista policial
## y pasado tau_grace. No sustituye a WantedManager (autoload): este lo posee,
## le pasa cada delta de amenaza y le pregunta el nivel de alerta continuo.
## Todo es escalar y O(1): ni nodos, ni arrays, ni cadenas.
##
## Detección visual O(1):
##   s = (R0 / d)^2 * cos^gamma(pi/2 * phi / phi_max) * (1 + v / v_ref)
## visto si s >= 1 (a velocidad cero y de frente, el alcance es R0).
## Nivel acústico:
##   L = L0 - 20 log10(d / d0) - sum(dL_occ)
## una unidad oye si L >= HEARING_DB.

const H_MAX := 5.0
## Gracia sin avistamientos antes de enfriar (igual que ThreatRules.GRACE).
const TAU_GRACE := 10.0
## Constante de enfriamiento: medio calor en ~35 s.
const LAMBDA := 0.02
const H_EPSILON := 0.01
## 20 puntos de amenaza (0-100) equivalen a 1 de calor.
const SEVERITY_PER_THREAT := 0.05
## Visión: alcance frontal, semicono y exponente del lóbulo.
const R0 := 90.0
const PHI_MAX := 1.745
const GAMMA := 1.5
const V_REF := 8.0
## Acústica: distancia de referencia, umbral de escucha y pérdida por muro.
const D0 := 1.0
const HEARING_DB := 50.0
const WALL_DB := 9.0
const INV_LN10 := 0.4342944819
## Regla nocturna de The Triangle.
const NIGHT_MIN := 0.5

var heat := 0.0
var unseen := 0.0


## Suma la severidad de un incidente (en unidades de calor).
func add_incident(severity: float) -> void:
	if severity <= 0.0:
		return
	heat = minf(heat + severity, H_MAX)


## Atajo para los deltas de amenaza de ThreatRules (0-100).
func add_threat(delta_threat: float) -> void:
	add_incident(delta_threat * SEVERITY_PER_THREAT)


## Un tick: con LOS se reinicia la gracia; sin ella, tras tau_grace, el calor
## cae con la solución exacta de dH/dt = -lambda H.
func step(dt: float, any_los: bool) -> void:
	if dt <= 0.0:
		return
	if any_los:
		unseen = 0.0
		return
	unseen += dt
	if unseen < TAU_GRACE or heat <= 0.0:
		return
	heat *= exp(-LAMBDA * dt)
	if heat < H_EPSILON:
		heat = 0.0


## Nivel de alerta entero (0-5) para PatrolTacticsSolver.
func alert_level() -> int:
	return clampi(int(heat + 0.25), 0, 5)


func reset() -> void:
	heat = 0.0
	unseen = 0.0


## Puntuación de detección visual (>= 1 significa visto). `phi` es el ángulo
## entre el morro del observador y el objetivo; fuera del cono vale 0.
static func visual_detection(d: float, phi: float, target_speed: float,
		r0: float = R0, phi_max: float = PHI_MAX) -> float:
	if phi >= phi_max:
		return 0.0
	var lobe := pow(cos(PI * 0.5 * clampf(phi, 0.0, phi_max) / phi_max), GAMMA)
	var range_term := (r0 * r0) / maxf(d * d, 1.0)
	return range_term * lobe * (1.0 + maxf(target_speed, 0.0) / V_REF)


static func is_seen(d: float, phi: float, target_speed: float) -> bool:
	return visual_detection(d, phi, target_speed) >= 1.0


static func log10(x: float) -> float:
	return log(maxf(x, 1.0e-6)) * INV_LN10


## Nivel sonoro en dB a distancia d con la pérdida de oclusión acumulada.
static func acoustic_level(l0: float, d: float, occlusion_db: float = 0.0,
		d0: float = D0) -> float:
	return l0 - 20.0 * log10(maxf(d, d0) / d0) - maxf(occlusion_db, 0.0)


## L0 de una fuente cuyo radio de escucha a campo abierto es `radius`.
static func source_level_for_radius(radius: float, d0: float = D0) -> float:
	return HEARING_DB + 20.0 * log10(maxf(radius, d0) / d0)


## Radio al que una fuente L0 se oye con `occlusion_db` de pérdida.
static func audible_radius(l0: float, occlusion_db: float = 0.0, d0: float = D0) -> float:
	return d0 * pow(10.0, (l0 - maxf(occlusion_db, 0.0) - HEARING_DB) / 20.0)


static func hears(l0: float, d: float, occlusion_db: float = 0.0) -> bool:
	return acoustic_level(l0, d, occlusion_db) >= HEARING_DB


## Regla nocturna de The Triangle: noche cerrada, 0 estrellas y desarmado.
static func allows_night_access(night_factor: float, stars: int, unarmed: bool) -> bool:
	return night_factor >= NIGHT_MIN and stars == 0 and unarmed
