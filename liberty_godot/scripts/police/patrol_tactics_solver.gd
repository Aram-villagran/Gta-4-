class_name PatrolTacticsSolver
extends RefCounted
## Táctica de una patrulla en O(1): crucero, interceptación, persecución o
## bloqueo de intersección. Sin nodos, arrays ni asignaciones por tick: la
## misma instancia se reutiliza y solo se escriben escalares y Vector3.

enum {
	PATROL_CRUISE = 0,
	ROUTE_INTERCEPT = 1,
	PURSUIT_ENGAGE = 2,
	INTERSECTION_BLOCK = 3,
}

## Resultado del último paso: modo, punto a seguir y velocidad objetivo.
var mode: int = PATROL_CRUISE
var desired_pos: Vector3 = Vector3.ZERO
var desired_speed_mps: float = 11.0
var block_hold_active := false
## Histeresis del bloqueo: una vez comprometido se mantiene al acercarse.
var _block_latched := false

## Paso lateral de la calle donde se planta el bloqueo (m).
const BLOCK_LANE_OFFSET := 1.6
## Por debajo de esta distancia al cruce se frena para quedarse plantado.
const BLOCK_SLOW_RADIUS := 4.5
## Velocidad mínima de un bloqueo antes de acercarse al cruce.
const BLOCK_HOLD_SPEED := 8.0
## Puerta de persecución (40 m) y de interceptación (12-65 m) al cuadrado.
const PURSUIT_SQ := 1600.0
const INTERCEPT_MIN_SQ := 144.0
const INTERCEPT_MAX_SQ := 4225.0
## Tiempo de anticipación por metro recorrido (1/24 s para el alcance actual).
const TAU_PER_METER := 0.0416667
## Tope del vector velocidad del objetivo en cada eje XZ (m/s).
const TARGET_VEL_LIMIT := 22.0


## Decide la táctica de este tick. `node_dir_xz` es el rumbo de calle
## normalizado (x, z), `block_pos` el cruce donde se quiere cortar el paso.
func step_patrol_tactics(node_pos: Vector3, node_dir_xz: Vector2,
		target_pos: Vector3, target_vel_xz: Vector2, block_pos: Vector3,
		cruise_speed_mps: float, alert_level: int) -> int:
	var lvl := clampi(alert_level, 0, 4)
	var max_pursuit_v := clampf(18.0 + 3.2 * float(lvl), 18.0, 32.0)
	var to_target := Vector3(target_pos.x - node_pos.x, 0.0,
		target_pos.z - node_pos.z)
	var dist_sq := to_target.length_squared()
	mode = PATROL_CRUISE
	block_hold_active = false
	desired_pos = target_pos
	desired_speed_mps = cruise_speed_mps
	if lvl <= 0:
		_block_latched = false
		return mode
	if dist_sq < PURSUIT_SQ:
		# Encima del objetivo: ir directo a por él.
		mode = PURSUIT_ENGAGE
		_block_latched = false
		desired_pos = target_pos
		desired_speed_mps = max_pursuit_v
	elif _try_block(node_pos, node_dir_xz, block_pos, cruise_speed_mps, lvl):
		mode = INTERSECTION_BLOCK
	elif dist_sq >= INTERCEPT_MIN_SQ and dist_sq <= INTERCEPT_MAX_SQ:
		desired_pos = _lead_point(target_pos, target_vel_xz, sqrt(dist_sq))
		desired_speed_mps = max_pursuit_v
		mode = ROUTE_INTERCEPT
	return mode


func _try_block(node_pos: Vector3, node_dir_xz: Vector2, block_pos: Vector3,
		cruise_speed_mps: float, lvl: int) -> bool:
	# Bloqueo: el cruce queda por delante del rumbo. La primera vez exige
	# 8 m de margen, una vez comprometido se mantiene hasta pasarlo.
	var to_block := Vector3(block_pos.x - node_pos.x, 0.0,
		block_pos.z - node_pos.z)
	var ahead_proj := to_block.dot(Vector3(node_dir_xz.x, 0.0,
		node_dir_xz.y))
	var d_blk := to_block.length()
	var gate := 0.0 if _block_latched else 8.0
	var block_ok := lvl >= 2 and ahead_proj > gate \
		and d_blk * d_blk <= INTERCEPT_MAX_SQ
	_block_latched = block_ok
	if not block_ok:
		return false
	var lane_sign := node_dir_xz.x * to_block.z \
		- node_dir_xz.y * to_block.x
	var side := 1.0 if lane_sign >= 0.0 else -1.0
	desired_pos = Vector3(
		block_pos.x - node_dir_xz.y * BLOCK_LANE_OFFSET * side,
		block_pos.y,
		block_pos.z + node_dir_xz.x * BLOCK_LANE_OFFSET * side)
	block_hold_active = d_blk < BLOCK_SLOW_RADIUS
	desired_speed_mps = maxf(cruise_speed_mps, BLOCK_HOLD_SPEED)
	if block_hold_active:
		desired_speed_mps *= clampf((d_blk - 1.2) / 3.3, 0.0, 1.0)
	return true


## Cortar la trayectoria: adelanta el punto por la velocidad actual del objetivo.
static func _lead_point(target_pos: Vector3, vel: Vector2, distance: float) -> Vector3:
	var tau := clampf(distance * TAU_PER_METER, 0.35, 2.40)
	return Vector3(
		target_pos.x + clampf(vel.x, -TARGET_VEL_LIMIT, TARGET_VEL_LIMIT) * tau,
		target_pos.y,
		target_pos.z + clampf(vel.y, -TARGET_VEL_LIMIT, TARGET_VEL_LIMIT) * tau)


## Velocidad de cualquier cuerpo (jugador a pie o en coche) sin asignar memoria.
static func body_velocity(body: Node) -> Vector3:
	if body is RigidBody3D:
		return (body as RigidBody3D).linear_velocity
	return (body as CharacterBody3D).velocity if body is CharacterBody3D else Vector3.ZERO
