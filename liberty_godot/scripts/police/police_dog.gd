extends CharacterBody3D
## Perro policía K-9: cuadrúpedo rápido que persigue al jugador y lo muerde.
## No salta ni vuela: solo corre en horizontal y cae con la gravedad.

const PoliceReserve := preload("res://scripts/police/police_reserve.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")

const RUN_SPEED := 9.0
const BITE_RANGE := 1.9
const BITE_DAMAGE := 14.0
const BITE_COOLDOWN := 1.6
const GRAVITY := 9.8
const LIFETIME := 35.0

const TURN_RATE := 9.0
const ACCEL_RATE := 7.0
const FUR_COLOR := Color(0.36, 0.23, 0.12)
const DARK_FUR := Color(0.17, 0.1, 0.05)

var _target = null
var _bite_timer := 0.0
var _lifetime := LIFETIME


func _ready() -> void:
	add_to_group("police")
	add_to_group("police_dogs")
	# Capa 4 (peatones) contra la capa 1 (mundo).
	collision_layer = 4
	collision_mask = 1
	_build_collision()
	_build_mesh()


func _physics_process(delta: float) -> void:
	_lifetime -= delta
	if _lifetime <= 0.0:
		_leave()
		return
	_bite_timer = maxf(_bite_timer - delta, 0.0)

	var target = _resolve_target()
	var desired := Vector3.ZERO
	var target_distance := INF
	if target != null and not GlobalSignals.is_player_dead:
		var to_target: Vector3 = target.global_position - global_position
		to_target.y = 0.0
		target_distance = to_target.length()
		if target_distance > BITE_RANGE * 0.7:
			desired = to_target.normalized() * RUN_SPEED
		if target_distance > 0.05:
			var yaw := atan2(-to_target.x, -to_target.z)
			rotation.y = lerp_angle(rotation.y, yaw,
				clampf(TURN_RATE * delta, 0.0, 1.0))

	_run(desired, delta)
	if target_distance < BITE_RANGE and _bite_timer <= 0.0:
		bite()


func _leave() -> void:
	PoliceReserve.leave(self)


## Vuelve al servicio desde la reserva.
func revive() -> void:
	_lifetime = LIFETIME
	_bite_timer = 0.0
	velocity = Vector3.ZERO


## Velocidad horizontal suavizada para que el giro no sea instantáneo.
func _run(desired: Vector3, delta: float) -> void:
	var blend := clampf(ACCEL_RATE * delta, 0.0, 1.0)
	velocity.x = lerp(velocity.x, desired.x, blend)
	velocity.z = lerp(velocity.z, desired.z, blend)
	# El perro no se mete al río ni a los canales.
	var ahead := global_position + velocity * delta
	if CityConfig.over_water(ahead, 0.5):
		velocity.x = 0.0
		velocity.z = 0.0
	if is_on_floor():
		velocity.y = -0.2
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


func bite() -> bool:
	var target = _resolve_target()
	if target == null:
		return false
	var to_target: Vector3 = target.global_position - global_position
	to_target.y = 0.0
	# Un margen extra evita fallar el mordisco justo al borde del alcance.
	if to_target.length() > BITE_RANGE + 0.6:
		return false
	var direction := -global_transform.basis.z
	if to_target.length() > 0.01:
		direction = to_target.normalized()
	target.take_damage(BITE_DAMAGE, direction * 6.0 + Vector3.UP * 2.0, false)
	_bite_timer = BITE_COOLDOWN
	return true


func distance_to_target() -> float:
	var target = _resolve_target()
	if target == null:
		return INF
	var to_target: Vector3 = target.global_position - global_position
	to_target.y = 0.0
	return to_target.length()


func is_alive() -> bool:
	return not is_queued_for_deletion()


func _resolve_target():
	if is_instance_valid(_target):
		return _target
	_target = get_tree().get_first_node_in_group("player")
	return _target


func _build_collision() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.0
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	collision.position = Vector3(0.0, 0.5, 0.0)
	add_child(collision)


func _build_mesh() -> void:
	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var fur := _make_material(FUR_COLOR, 0.88)
	var dark := _make_material(DARK_FUR, 0.94)
	_add_box(visual, "Body", Vector3(0.35, 0.45, 1.1),
		Vector3(0.0, 0.55, 0.0), fur)
	_add_box(visual, "Head", Vector3(0.3, 0.34, 0.4),
		Vector3(0.0, 0.7, -0.62), fur)
	_add_box(visual, "Snout", Vector3(0.18, 0.16, 0.26),
		Vector3(0.0, 0.62, -0.9), dark)
	_add_box(visual, "EarLeft", Vector3(0.08, 0.16, 0.06),
		Vector3(-0.1, 0.92, -0.58), dark)
	_add_box(visual, "EarRight", Vector3(0.08, 0.16, 0.06),
		Vector3(0.1, 0.92, -0.58), dark)
	var tail := _add_box(visual, "Tail", Vector3(0.1, 0.1, 0.42),
		Vector3(0.0, 0.7, 0.72), dark)
	tail.rotation.x = -0.5
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_add_box(visual, "Leg", Vector3(0.1, 0.35, 0.12),
				Vector3(x * 0.13, 0.18, z * 0.38), dark)


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_box(parent: Node3D, box_name: String, size: Vector3,
		box_position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = mesh
	instance.position = box_position
	parent.add_child(instance)
	return instance
