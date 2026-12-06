extends Node3D
## Cámara de persecución: SpringArm3D con colisión y Camera3D al final.
## Reutiliza los valores de follow_camera.cpp: 6,5 m detrás y 1,1 m de alto
## al conducir, con suavizado de guiñada de 4 s⁻¹; a pie el brazo es más
## corto y responde más rápido.

const DRIVING_LENGTH := 6.5
const DRIVING_HEIGHT := 1.1
const DRIVING_SMOOTH := 4.0
const FOOT_LENGTH := 4.2
const FOOT_HEIGHT := 1.45
const FOOT_SMOOTH := 10.0
const COLLISION_MARGIN := 0.3
const PITCH := -0.12
const POSITION_SMOOTH := 18.0

@onready var arm: SpringArm3D = $SpringArm3D

var _target: Node3D = null
var _driving := false
var _yaw := 0.0


func _ready() -> void:
	add_to_group("camera")
	arm.margin = COLLISION_MARGIN
	arm.spring_length = FOOT_LENGTH


func set_target(target: Node3D, driving: bool) -> void:
	if _target != null and is_instance_valid(_target) and _target is CollisionObject3D:
		arm.clear_excluded_objects()
	_target = target
	_driving = driving
	if target != null and target is CollisionObject3D:
		arm.add_excluded_object((target as CollisionObject3D).get_rid())
	arm.spring_length = DRIVING_LENGTH if driving else FOOT_LENGTH
	if target != null:
		_yaw = target.global_rotation.y
		global_position = target.global_position + _height_offset()


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var desired := _target.global_position + _height_offset()
	global_position = global_position.lerp(desired, 1.0 - exp(-POSITION_SMOOTH * delta))
	var rate := DRIVING_SMOOTH if _driving else FOOT_SMOOTH
	_yaw = lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-rate * delta))
	rotation = Vector3(PITCH, _yaw, 0.0)


func _height_offset() -> Vector3:
	return Vector3.UP * (DRIVING_HEIGHT if _driving else FOOT_HEIGHT)
