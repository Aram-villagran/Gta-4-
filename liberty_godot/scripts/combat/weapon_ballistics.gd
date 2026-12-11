extends RefCounted
## Balística exterior en un pool fijo de 64 proyectiles: sin nodos por bala ni
## asignaciones por tick. Integración semi-implícita de
##   dv/dt = g - (rho * Cd(Ma) * A / (2 m)) * |v| * v
## con rebote en metal de vehículo cuando el ángulo de incidencia (medido desde
## la normal) supera THETA_CRIT. El anfitrión lanza rayos sobre el segmento
## prev_pos -> pos de cada bala y llama a resolve_hit(); el solver no toca el
## árbol de escena.
##
## Incluye RecoilOscillator: retroceso de segundo orden asimétrico
## (zeta_kick < zeta_rec) en pitch y yaw que consumen chase_camera.gd y
## weapon_prop.gd.

const MAX_PROJECTILES := 64
const GRAVITY := Vector3(0.0, -9.81, 0.0)
const AIR_DENSITY := 1.225
const SPEED_OF_SOUND := 343.0
## Rebote: por encima de 72° desde la normal la bala resbala sobre la chapa.
const THETA_CRIT := 1.2566
## Pérdida de velocidad en el rebote (1 - kappa_e).
const KAPPA_E := 0.38
const MIN_SPEED := 25.0
const MAX_LIFE := 4.0
## Proyectil de pistola 9 mm por defecto: 8 g y 9 mm de calibre.
const DEFAULT_MASS := 0.008
const DEFAULT_AREA := 6.36e-5

## Estado estructurado de arrays empaquetados preasignados en _init().
var pos := PackedVector3Array()
var prev_pos := PackedVector3Array()
var vel := PackedVector3Array()
var drag_k := PackedFloat32Array()
var life := PackedFloat32Array()
var active := PackedByteArray()
var ricochets := PackedByteArray()
var count := 0
var _cursor := 0


func _init() -> void:
	pos.resize(MAX_PROJECTILES)
	prev_pos.resize(MAX_PROJECTILES)
	vel.resize(MAX_PROJECTILES)
	drag_k.resize(MAX_PROJECTILES)
	life.resize(MAX_PROJECTILES)
	active.resize(MAX_PROJECTILES)
	ricochets.resize(MAX_PROJECTILES)
	clear()


func clear() -> void:
	active.fill(0)
	ricochets.fill(0)
	count = 0
	_cursor = 0


## Coeficiente de arrastre G1 simplificado según el número de Mach: plano en
## subsónico, pico transónico y caída suave en supersónico.
static func drag_coefficient(mach: float) -> float:
	if mach < 0.8:
		return 0.30
	if mach < 1.0:
		return lerpf(0.30, 0.48, (mach - 0.8) * 5.0)
	if mach < 1.2:
		return 0.48
	return maxf(0.48 - (mach - 1.2) * 0.075, 0.30)


## Dispara: ocupa la primera ranura libre (o recicla la más antigua).
func spawn(origin: Vector3, velocity: Vector3, mass: float = DEFAULT_MASS,
		area: float = DEFAULT_AREA) -> int:
	var slot := -1
	for n in MAX_PROJECTILES:
		var i := (_cursor + n) % MAX_PROJECTILES
		if active[i] == 0:
			slot = i
			break
	if slot < 0:
		slot = _cursor
	else:
		count += 1
	_cursor = (slot + 1) % MAX_PROJECTILES
	pos[slot] = origin
	prev_pos[slot] = origin
	vel[slot] = velocity
	drag_k[slot] = AIR_DENSITY * area / (2.0 * maxf(mass, 0.0001))
	life[slot] = 0.0
	ricochets[slot] = 0
	active[slot] = 1
	return slot


## Euler semi-implícito: primero la velocidad, luego la posición con la
## velocidad nueva. Estable con dt de física y sin asignar memoria.
func step(dt: float) -> void:
	if dt <= 0.0 or count == 0:
		return
	for i in MAX_PROJECTILES:
		if active[i] == 0:
			continue
		var v: Vector3 = vel[i]
		var speed := v.length()
		var cd := drag_coefficient(speed / SPEED_OF_SOUND)
		v += (GRAVITY - v * (drag_k[i] * cd * speed)) * dt
		vel[i] = v
		prev_pos[i] = pos[i]
		pos[i] = pos[i] + v * dt
		life[i] += dt
		if life[i] > MAX_LIFE or v.length_squared() < MIN_SPEED * MIN_SPEED:
			kill(i)


func kill(i: int) -> void:
	if i < 0 or i >= MAX_PROJECTILES or active[i] == 0:
		return
	active[i] = 0
	count -= 1


## Ángulo de incidencia medido desde la normal: acos((-v·n)/|v|).
static func incidence_angle(v: Vector3, n: Vector3) -> float:
	var speed := v.length()
	if speed < 0.0001:
		return 0.0
	return acos(clampf(-v.dot(n) / speed, -1.0, 1.0))


## Velocidad reflejada y atenuada por (1 - kappa_e).
static func ricochet_velocity(v: Vector3, n: Vector3) -> Vector3:
	return (v - 2.0 * v.dot(n) * n) * (1.0 - KAPPA_E)


## El anfitrión informa de un impacto. Devuelve true si la bala rebota (solo
## en metal y con incidencia rasante); si no, la bala se detiene.
func resolve_hit(i: int, point: Vector3, normal: Vector3, metal: bool) -> bool:
	if i < 0 or i >= MAX_PROJECTILES or active[i] == 0:
		return false
	var v: Vector3 = vel[i]
	if metal and ricochets[i] < 2 and incidence_angle(v, normal) > THETA_CRIT:
		vel[i] = ricochet_velocity(v, normal)
		pos[i] = point + normal * 0.01
		prev_pos[i] = pos[i]
		ricochets[i] += 1
		return true
	kill(i)
	return false


## Retroceso de segundo orden por eje: x'' + 2 zeta w x' + w^2 x = 0, con
## zeta_kick mientras el arma sube (x·x' > 0) y zeta_rec al volver.
class RecoilOscillator extends RefCounted:
	const OMEGA := 26.0
	const ZETA_KICK := 0.32
	const ZETA_REC := 0.92
	const MAX_ANGLE := 0.35
	var pitch := 0.0
	var yaw := 0.0
	var pitch_v := 0.0
	var yaw_v := 0.0

	## Impulso angular en rad/s sobre cada eje.
	func kick(pitch_rate: float, yaw_rate: float) -> void:
		pitch_v += pitch_rate
		yaw_v += yaw_rate

	static func zeta_for(x: float, v: float) -> float:
		return ZETA_KICK if x * v > 0.0 else ZETA_REC

	func step(dt: float) -> void:
		if dt <= 0.0:
			return
		var z := zeta_for(pitch, pitch_v)
		pitch_v += (-2.0 * z * OMEGA * pitch_v - OMEGA * OMEGA * pitch) * dt
		pitch = clampf(pitch + pitch_v * dt, -MAX_ANGLE, MAX_ANGLE)
		z = zeta_for(yaw, yaw_v)
		yaw_v += (-2.0 * z * OMEGA * yaw_v - OMEGA * OMEGA * yaw) * dt
		yaw = clampf(yaw + yaw_v * dt, -MAX_ANGLE, MAX_ANGLE)
		if absf(pitch) + absf(yaw) + absf(pitch_v) + absf(yaw_v) < 1.0e-5:
			reset()

	func reset() -> void:
		pitch = 0.0
		yaw = 0.0
		pitch_v = 0.0
		yaw_v = 0.0
