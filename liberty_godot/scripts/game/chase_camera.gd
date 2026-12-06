extends Node3D
## Cámara de persecución con cuatro vistas (V): 3ª cercana, 3ª lejana, cofre y
## primera persona. En las dos primeras usa SpringArm3D con colisión; en las
## otras coloca la cámara directamente sobre el vehículo.

const MODES: Array[Dictionary] = [
	{"name": "3ª cercana", "length": 6.5, "height": 1.1, "pitch": -0.12, "direct": false, "z": 0.0},
	{"name": "3ª lejana", "length": 11.0, "height": 2.5, "pitch": -0.2, "direct": false, "z": 0.0},
	{"name": "Cámara sobre el cofre", "length": 0.05, "height": 0.95, "pitch": -0.03, "direct": true, "z": -1.7},
	{"name": "1ª persona", "length": 0.05, "height": 1.18, "pitch": -0.03, "direct": true, "z": 0.15},
]

const FOOT_LENGTH := 4.2
const FOOT_HEIGHT := 1.45
const FOOT_SMOOTH := 10.0
const DRIVING_SMOOTH := 4.0
const COLLISION_MARGIN := 0.3
const POSITION_SMOOTH := 18.0

@onready var arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var _target: Node3D = null
var _driving := false
var _yaw := 0.0
var _mode := 0
var _crouched := false


func _ready() -> void:
	add_to_group("camera")
	arm.margin = COLLISION_MARGIN
	arm.spring_length = FOOT_LENGTH


func set_crouched(value: bool) -> void:
	_crouched = value


func set_target(target: Node3D, driving: bool) -> void:
	if _target != null and is_instance_valid(_target) and _target is CollisionObject3D:
		arm.clear_excluded_objects()
	_target = target
	_driving = driving
	_mode = 0
	if target != null and target is CollisionObject3D:
		arm.add_excluded_object((target as CollisionObject3D).get_rid())
	_apply_mode()
	if target != null:
		_yaw = target.global_rotation.y
		global_position = target.global_position + _height_offset()


func cycle_mode() -> String:
	_mode = (_mode + 1) % MODES.size()
	_apply_mode()
	return mode_name()


func mode_name() -> String:
	return MODES[_mode]["name"] if _driving else "A pie"


func _apply_mode() -> void:
	if not _driving:
		arm.spring_length = FOOT_LENGTH
		rotation = Vector3(-0.12, _yaw, 0.0)
		return
	var mode: Dictionary = MODES[_mode]
	arm.spring_length = mode["length"]
	rotation = Vector3(mode["pitch"], _yaw, 0.0)


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var rate := DRIVING_SMOOTH if _driving else FOOT_SMOOTH
	var mode: Dictionary = MODES[_mode] if _driving else {}
	var direct: bool = _driving and bool(mode.get("direct", false))

	if direct:
		# Cofre y primera persona: posición fija respecto al coche, sin rebote.
		_yaw = lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-rate * 2.0 * delta))
		var basis := Basis(Vector3.UP, _yaw)
		global_position = _target.global_position \
			+ basis * Vector3(0.0, mode["height"], mode["z"])
		rotation = Vector3(mode["pitch"], _yaw, 0.0)
		return

	var desired := _target.global_position + _height_offset()
	global_position = global_position.lerp(desired, 1.0 - exp(-POSITION_SMOOTH * delta))
	_yaw = lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-rate * delta))
	var pitch: float = mode["pitch"] if _driving else -0.12
	rotation = Vector3(pitch, _yaw, 0.0)


func _height_offset() -> Vector3:
	if _driving:
		return Vector3.UP * float(MODES[_mode]["height"])
	return Vector3.UP * (1.05 if _crouched else FOOT_HEIGHT)
