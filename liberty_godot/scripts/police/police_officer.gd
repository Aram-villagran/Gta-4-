extends CharacterBody3D
## Oficial de policía a pie: persigue al jugador y dispara cuando está a tiro.

const SPEED := 4.5
const SHOOT_RANGE := 28.0
const SHOOT_COOLDOWN := 0.9
const DAMAGE := 12.0
const GRAVITY := 9.8
const HEALTH := 60.0

var _player_target = null
var _health := HEALTH
var _shoot_timer := 0.0
var _aim_timer := 0.0
var _active := true
var _collision_shape: CollisionShape3D = null
var _mesh: Node3D = null


func _ready() -> void:
	add_to_group("police_officers")
	add_to_group("peds_hostile")
	_collision_shape = $CollisionShape3D
	_mesh = $Visual


func set_player_target(target) -> void:
	_player_target = target


func _physics_process(delta: float) -> void:
	if not _active:
		return
	if not is_instance_valid(_player_target):
		_player_target = get_tree().get_first_node_in_group("player")
		if _player_target == null:
			return

	_shoot_timer = maxf(_shoot_timer - delta, 0.0)
	_aim_timer = maxf(_aim_timer - delta, 0.0)

	var to_target: Vector3 = _player_target.global_position - global_position
	to_target.y = 0.0
	var dist: float = to_target.length()

	# Movimiento: mantener distancia media de tiro
	var target_vel := Vector3.ZERO
	if dist > SHOOT_RANGE * 0.7:
		target_vel = to_target.normalized() * SPEED
	elif dist < SHOOT_RANGE * 0.3:
		target_vel = -to_target.normalized() * SPEED

	velocity.x = target_vel.x
	velocity.z = target_vel.z

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# Orientar hacia el objetivo
	if dist > 0.5:
		rotation.y = atan2(to_target.x, to_target.z)

	# Disparar
	if dist <= SHOOT_RANGE and _shoot_timer <= 0.0 and _aim_timer <= 0.0:
		_shoot_at_target()


func _shoot_at_target() -> void:
	_shoot_timer = SHOOT_COOLDOWN
	var from := global_position + Vector3(0, 1.2, 0)
	var to: Vector3 = _player_target.global_position + Vector3(0, 1.0, 0)
	var dir: Vector3 = (to - from).normalized()

	# Verificar línea de visión
	var space_state = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var result = space_state.intersect_ray(query)

	if result and result.collider != _player_target:
		return  # Obstáculo en medio

	# Aplicar daño al jugador (si tiene método)
	if _player_target.has_method("take_damage"):
		_player_target.take_damage(DAMAGE, dir * 4.0, true)

	# Efecto de disparo
	SfxManager.play_gunshot(0, from)
	_spawn_shot_tracer(from, to)


func _spawn_shot_tracer(from: Vector3, to: Vector3) -> void:
	var line := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	line.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.9, 0.3, 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.8, 0.2, 1.0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override = material
	get_tree().root.add_child(line)
	var tween := create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(line.queue_free)


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if not _active:
		return
	_health -= amount
	if from_player:
		WantedManager.add_crime("police_shot")
	if _health <= 0.0:
		_die(impulse)


func _die(impulse: Vector3) -> void:
	_active = false
	set_physics_process(false)
	if _collision_shape:
		_collision_shape.disabled = true
	if _mesh:
		_mesh.visible = false
	collision_layer = 0
	collision_mask = 0

	# Ragdoll simple
	var ragdoll := RigidBody3D.new()
	ragdoll.mass = 90.0
	ragdoll.global_transform = global_transform
	ragdoll.linear_velocity = impulse * 0.5
	ragdoll.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.15, 0.35, 1.0)
	mesh.material = mat
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	ragdoll.add_child(inst)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.9
	collision.shape = shape
	ragdoll.add_child(collision)
	get_parent().add_child(ragdoll)

	var timer := Timer.new()
	timer.wait_time = 12.0
	timer.one_shot = true
	timer.timeout.connect(ragdoll.queue_free.bind())
	ragdoll.add_child(timer)
	timer.start()