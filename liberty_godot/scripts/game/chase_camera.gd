extends Node3D
## Cámara de persecución con tres vistas (V): 3ª cercana, 3ª lejana y cofre.
## Es el único dueño del FOV: base 68, bonus de velocidad y lo que pida el arma.
## En coche el ratón horizontal gira la cabeza y vuelve solo al frente.

const MouseLook := preload("res://scripts/player/mouse_look.gd")
const WeaponBallistics := preload("res://scripts/combat/weapon_ballistics.gd")
const CameraOcclusion := preload("res://scripts/game/camera_occlusion.gd")

const MODES: Array[Dictionary] = [
	{"name": "3ª cercana", "length": 5.2, "height": 1.35, "direct": false, "z": 0.0},
	{"name": "3ª lejana", "length": 11.0, "height": 2.5, "direct": false, "z": 0.0},
	{"name": "Cámara sobre el cofre", "length": 0.05, "height": 0.95, "direct": true, "z": -1.7},
]

## Pivote a pie: hombro derecho del jugador.
const SHOULDER := Vector3(0.55, 1.55, 0.0)
const COVER_DROP := 0.4
const FOOT_LENGTH := 2.8
const ADS_LENGTH := 1.4
const FOOT_SMOOTH := 10.0
const DRIVING_SMOOTH := 4.0
const COLLISION_MARGIN := 0.25
## Más lejos que esto en un tick es un teletransporte: la cámara salta con el objetivo.
const JUMP_M := 12.0
const POSITION_SMOOTH := 18.0
## Altura amortiguada aparte: los baches no hacen temblar la vista.
const HEIGHT_SMOOTH := 7.0
## Pitch: ±70° en 3ª persona (a pie y en coche), ±45° en la vista de cofre.
const PITCH_LIMIT := 1.2217
const DIRECT_PITCH_LIMIT := 0.7854
const PITCH_SMOOTH := 22.0
## Giro de cabeza en coche: ±150° a cada lado del morro.
const LOOK_LIMIT := 2.6180
## Segundos sin mover el ratón antes de que la vista vuelva al frente.
const LOOK_IDLE := 1.2
## k del retorno: 1 - exp(-6*delta), constante de tiempo ≈ 0.17 s, 95 % en
## medio segundo. Vuelve interpolado, nunca de golpe.
const LOOK_RETURN := 6.0
## Retroceso de 2.º orden (weapon_ballistics.gd): grados de pico -> rad/s de
## impulso, el desvío lateral alterna de lado y vale el 15 % del vertical.
const RECOIL_KICK := 36.0
const RECOIL_YAW_SHARE := 0.15
const FOV_BASE := 68.0
const FOV_GAIN := 4.0
const FOV_SMOOTH := 12.0
const ARM_GAIN := 0.6
const TOP_KMH := 120.0
## Hombro 3ª persona: desplazamiento lateral y zoom al apuntar, suavizados.
const SHOULDER_SIDE := 0.35
const SHOULDER_AIM := 0.16
const SHOULDER_SMOOTH := 7.0
## La cámara acompaña una cuarta parte del balanceo, con tope de 2°.
const ROLL_SHARE := 0.25
const ROLL_LIMIT := 0.0349
const GROUND_CLEARANCE := 0.25

@onready var arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var _target: Node3D = null
var _driving := false
var _yaw := 0.0
var _look_yaw := 0.0
var _look_idle := 0.0
var _mode := 0
var _crouched := false
var _pitch := 0.0
var _pitch_target := 0.0
var _recoil := WeaponBallistics.RecoilOscillator.new()
var _recoil_side := 1.0
var _shoulder := 0.0
var _aim_blend := 0.0
var _weapon_system: Node = null
## Rayo de suelo reutilizado: cada tick solo se mueven los extremos.
var _ray := PhysicsRayQueryParameters3D.new()
var _ray_exclude: Array[RID] = []
## Oclusión por esfera (camera_occlusion.gd) y largo pedido antes de recortar.
var _occlusion: CameraOcclusion = CameraOcclusion.new()
var _free_length: float = FOOT_LENGTH


func _ready() -> void:
	add_to_group("camera")
	arm.margin = COLLISION_MARGIN
	arm.collision_mask = 0
	arm.spring_length = FOOT_LENGTH
	_ray.collision_mask = 1
	_ray.exclude = _ray_exclude


func set_crouched(value: bool) -> void:
	_crouched = value


func set_target(target: Node3D, driving: bool) -> void:
	_target = target
	_driving = driving
	_mode = 0
	_look_yaw = 0.0
	_look_idle = 0.0
	_ray_exclude.clear()
	if target != null and target is CollisionObject3D:
		_ray_exclude.append((target as CollisionObject3D).get_rid())
	_ray.exclude = _ray_exclude
	var player: Node = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var ignored: Array[Node] = [target, player]
	_occlusion.set_excluded(ignored)
	_apply_mode()
	if target != null:
		_yaw = target.global_rotation.y
		global_position = target.global_position + _height_offset()
		reset_physics_interpolation()


func cycle_mode() -> String:
	_mode = (_mode + 1) % MODES.size()
	_apply_mode()
	return mode_name()


func mode_name() -> String:
	return MODES[_mode]["name"] if _driving else "A pie"


func _apply_mode() -> void:
	arm.spring_length = float(MODES[_mode]["length"]) if _driving else FOOT_LENGTH
	camera.fov = FOV_BASE
	var limit := _pitch_limit()
	_pitch_target = clampf(_pitch_target, -limit, limit)
	_pitch = clampf(_pitch, -limit, limit)
	rotation = Vector3(_pitch, _yaw + _look_yaw, 0.0)


## Ratón vertical → pitch. Mover arriba mira arriba, al apuntar va a la mitad.
func look_vertical(pixels: float) -> void:
	var limit := _pitch_limit()
	_pitch_target = clampf(_pitch_target - pixels * MouseLook.sensitivity(),
		-limit, limit)


## Ratón horizontal → giro de cabeza relativo al coche. A pie lo gobierna el
## jugador con su propio giro, así que aquí no tiene efecto.
func look_horizontal(pixels: float) -> void:
	if not _driving:
		return
	_look_yaw = clampf(_look_yaw - pixels * MouseLook.sensitivity(),
		-LOOK_LIMIT, LOOK_LIMIT)
	_look_idle = 0.0


func add_recoil(degrees: float) -> void:
	var rate := deg_to_rad(degrees) * RECOIL_KICK
	_recoil.kick(rate, rate * RECOIL_YAW_SHARE * _recoil_side)
	_recoil_side = -_recoil_side


func pitch_degrees() -> float:
	return rad_to_deg(_pitch)


## Pitch instantáneo del oscilador de retroceso (rad), para el arma en mano.
func recoil_pitch() -> float:
	return _recoil.pitch


func _pitch_limit() -> float:
	if _driving and bool(MODES[_mode].get("direct", false)):
		return DIRECT_PITCH_LIMIT
	return PITCH_LIMIT


func _unhandled_input(event: InputEvent) -> void:
	if _target == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if GlobalSignals.ui_blocking or GlobalSignals.is_player_dead:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		look_vertical(motion.relative.y)
		look_horizontal(motion.relative.x)


func _physics_process(delta: float) -> void:
	_update_look(delta)
	if _target == null or not is_instance_valid(_target):
		return
	if _driving and bool(MODES[_mode]["direct"]):
		_ride_hood(delta)
	else:
		_follow(delta)
	_update_fov(delta)


## Cabeceo con retroceso y vuelta de la vista al frente.
func _update_look(delta: float) -> void:
	_recoil.step(delta)
	var limit := _pitch_limit()
	_pitch = lerpf(_pitch, clampf(_pitch_target + _recoil.pitch, -limit, limit),
		1.0 - exp(-PITCH_SMOOTH * delta))
	_look_idle += delta
	if _look_idle >= LOOK_IDLE:
		_look_yaw = lerpf(_look_yaw, 0.0, 1.0 - exp(-LOOK_RETURN * delta))
		if absf(_look_yaw) < 0.001:
			_look_yaw = 0.0
	var aiming := MouseLook.aiming and not _driving
	var blend := 1.0 - exp(-SHOULDER_SMOOTH * delta)
	_aim_blend = lerpf(_aim_blend, 1.0 if aiming else 0.0, blend)
	_shoulder = lerpf(_shoulder, SHOULDER_AIM if aiming else SHOULDER_SIDE, blend)


## Cofre: posición fija respecto al coche, sin rebote ni viewmodel.
func _ride_hood(delta: float) -> void:
	_yaw = lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-DRIVING_SMOOTH * 2.0 * delta))
	global_position = _target.global_position \
		+ Basis(Vector3.UP, _yaw) * Vector3(0.0, MODES[_mode]["height"], MODES[_mode]["z"])
	rotation = Vector3(_pitch, _yaw + _look_yaw + _recoil.yaw, 0.0)


## Tercera persona: sigue al objetivo con retardo, balanceo y brazo elástico.
func _follow(delta: float) -> void:
	var desired := _target.global_position + _height_offset() \
		+ Basis(Vector3.UP, _yaw) * Vector3(_shoulder, 0.0, 0.0)
	var jumped := global_position.distance_squared_to(desired) > JUMP_M * JUMP_M
	var next := global_position.lerp(desired, 1.0 - exp(-POSITION_SMOOTH * delta))
	next.y = lerpf(global_position.y, desired.y, 1.0 - exp(-HEIGHT_SMOOTH * delta))
	global_position = desired if jumped else next
	var rate := DRIVING_SMOOTH if _driving else FOOT_SMOOTH
	_yaw = _target.global_rotation.y if jumped \
		else lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-rate * delta))
	var tilt := 0.0
	if _driving:
		_free_length = float(MODES[_mode]["length"]) + ARM_GAIN * _speed_ratio()
		var body := _target.global_transform.basis
		tilt = clampf(atan2(body.x.y, body.y.y) * ROLL_SHARE, -ROLL_LIMIT, ROLL_LIMIT)
	else:
		_free_length = lerpf(FOOT_LENGTH, ADS_LENGTH, _aim_blend)
	rotation = Vector3(_pitch, _yaw + _look_yaw + _recoil.yaw, tilt)
	_occlude(delta)
	if jumped:
		reset_physics_interpolation()


## Barre la esfera del hombro a la lente y recorta el brazo antes del muro.
func _occlude(delta: float) -> void:
	var pivot: Vector3 = arm.global_position
	var desired: Vector3 = pivot + arm.global_transform.basis.z * _free_length
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var clear: float = _occlusion.free_length(space, pivot, desired)
	arm.spring_length = _occlusion.smoothed(clear, delta)
	_lift_above_ground()


## Al mirar arriba el brazo baja la cámara: nunca por debajo del suelo + 0.25 m.
func _lift_above_ground() -> void:
	var floor_y := _target.global_position.y
	if _target is CollisionObject3D:
		_ray.from = _target.global_position + Vector3.UP * 1.5
		_ray.to = _target.global_position + Vector3.DOWN * 3.0
		var hit: Dictionary = _target.get_world_3d().direct_space_state.intersect_ray(_ray)
		if not hit.is_empty():
			floor_y = hit["position"].y
	var lowest := floor_y + GROUND_CLEARANCE
	var camera_y := global_position.y - sin(_pitch) * arm.spring_length
	if camera_y < lowest:
		global_position.y += lowest - camera_y


## FOV: base 68 + velocidad en coche, y el arma puede pedir ADS o zoom.
func _update_fov(delta: float) -> void:
	var base := FOV_BASE + (FOV_GAIN * _speed_ratio() if _driving else 0.0)
	var target := base
	var rate := FOV_SMOOTH
	var weapons := _weapons()
	if weapons != null:
		var requested: float = weapons.fov_target(base)
		if requested > 0.0:
			target = requested
			rate = weapons.fov_rate()
	camera.fov = lerpf(camera.fov, target, 1.0 - exp(-rate * delta))


func _weapons() -> Node:
	if not is_instance_valid(_weapon_system):
		var player := get_tree().get_first_node_in_group("player")
		_weapon_system = null if player == null else player.get_node_or_null("WeaponSystem")
	return _weapon_system


## 0 a 120 km/h en proporción 0..1. Un ancla sin física real cuenta como parada.
func _speed_ratio() -> float:
	var velocity: Variant = _target.get("linear_velocity")
	return clampf(velocity.length() * 3.6 / TOP_KMH, 0.0, 1.0) if velocity is Vector3 else 0.0


func _height_offset() -> Vector3:
	if _driving:
		return Vector3.UP * float(MODES[_mode]["height"])
	var shoulder := SHOULDER - Vector3(0.0, COVER_DROP if _crouched else 0.0, 0.0)
	return _target.global_transform.basis * shoulder
