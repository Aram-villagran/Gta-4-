extends CharacterBody3D
## Peatón civil con IA de navegación por aceras y física ragdoll al morir.
## Grupo: "pedestrians". Estados: walk, flee, dead.

const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")

const WALK_SPEED := 2.2
const FLEE_SPEED := 6.5
const ACCELERATION := 8.0
const JUMP_VELOCITY := 4.5
const GRAVITY := 9.8

## IA
const SIDEWALK_HEIGHT := 0.18
const WANDER_RADIUS := 12.0
const FLEE_DURATION := 6.0
const RECYCLE_DISTANCE := 160.0
const HEALTH := 25.0
const MONEY_DROP_MIN := 5
const MONEY_DROP_MAX := 40

var _state := "walk"  # walk, flee, dead
var _state_timer := 0.0
var _target_pos: Vector3 = Vector3.ZERO
var _wander_center: Vector3 = Vector3.ZERO
var _health := HEALTH
var _player_ref = null
var _active := true
var _collision_shape: CollisionShape3D = null
var _mesh_instance: Node3D = null

@onready var _animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("pedestrians")
	_collision_shape = $CollisionShape3D
	_mesh_instance = $Visual
	_build_animations()
	_pick_wander_center()
	_pick_new_target()
	_animation_player.play("walk")


func _build_animations() -> void:
	_animation_player.root_node = NodePath("..")
	var lib := AnimationLibrary.new()
	lib.add_animation("walk", _make_bob_animation(1.0, 0.06))
	lib.add_animation("run", _make_bob_animation(0.55, 0.12))
	_animation_player.add_animation_library("", lib)


func _make_bob_animation(duration: float, height: float) -> Animation:
	var anim := Animation.new()
	anim.length = duration
	anim.loop_mode = Animation.LOOP_LINEAR
	var track := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(track, NodePath("Visual:position:y"))
	anim.track_insert_key(track, 0.0, 0.0)
	anim.track_insert_key(track, duration * 0.5, height)
	anim.track_insert_key(track, duration, 0.0)
	return anim



func _physics_process(delta: float) -> void:
	if not _active:
		return

	if not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player")

	if _state == "dead":
		_check_recycle()
		return

	_state_timer += delta
	_check_recycle()
	_check_nearby_threats()
	_update_movement(delta)

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()
	_check_vehicle_impact()


func _check_vehicle_impact() -> void:
	# Atropello: si un vehículo rápido nos golpea, salimos despedidos.
	for i in get_slide_collision_count():
		var collider = get_slide_collision(i).get_collider()
		if collider == null or not collider.is_in_group("vehicles"):
			continue
		if not collider is RigidBody3D:
			continue
		var vehicle_speed: Vector3 = collider.linear_velocity
		if vehicle_speed.length() > 3.0:
			var impulse: Vector3 = vehicle_speed.normalized() * vehicle_speed.length() \
				+ Vector3.UP * 2.0
			take_damage(HEALTH, impulse, false)
			return


func _check_recycle() -> void:
	if _player_ref == null:
		return
	if global_position.distance_to(_player_ref.global_position) > RECYCLE_DISTANCE:
		_recycle()


func _recycle() -> void:
	if _state == "dead":
		queue_free()
		return
	_pick_wander_center()
	_pick_new_target()
	global_position = _find_spawn_on_sidewalk()
	velocity = Vector3.ZERO
	_state = "walk"
	_state_timer = 0.0
	_health = HEALTH
	_active = true
	_enable_character_mode()


func _find_spawn_on_sidewalk() -> Vector3:
	for i in 12:
		var angle := randf_range(-PI, PI)
		var dist: float = randf_range(8.0, 25.0)
		var pos := _wander_center + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var space_state = get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and absf(result.position.y - SIDEWALK_HEIGHT) < 0.5:
			return result.position + Vector3(0, 1.0, 0)
	return _wander_center + Vector3(0, SIDEWALK_HEIGHT + 1.0, 0)


func _pick_wander_center() -> void:
	# Elegir una acera aleatoria (centro de manzana)
	var col := randi_range(0, 3)
	var row := randi_range(0, 2)
	_wander_center = Vector3(-75.0 + col * 50.0, 0.0, -50.0 + row * 50.0)


func _pick_new_target() -> void:
	var angle := randf_range(-PI, PI)
	var dist: float = randf_range(3.0, WANDER_RADIUS)
	_target_pos = _wander_center + Vector3(cos(angle), 0.0, sin(angle)) * dist
	# Asegurar que esté en la acera (y ≈ 0.18)
	_target_pos.y = SIDEWALK_HEIGHT + 0.5


func _check_nearby_threats() -> void:
	if _player_ref == null:
		return

	var to_player: Vector3 = _player_ref.global_position - global_position
	var dist: float = to_player.length()

	# Detectar disparos: si el jugador disparó recientemente (señal global)
	if dist < 35.0 and _state == "walk":
		if GlobalSignals.shots_fired_recently:
			_start_flee()

	# Detectar vehículos fuera de control cerca
	var space_state = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.5, 0), _player_ref.global_position + Vector3(0, 0.5, 0))
	query.collision_mask = 2  # layer vehículos
	var result = space_state.intersect_ray(query)
	if result and result.collider.is_in_group("vehicles"):
		var vehicle = result.collider
		if vehicle.speed_kmh() > 30.0 and dist < 12.0:
			_start_flee()


func _start_flee() -> void:
	_state = "flee"
	_state_timer = 0.0
	_animation_player.play("run")
	# Huir en dirección opuesta al jugador
	if _player_ref:
		var away: Vector3 = (global_position - _player_ref.global_position).normalized()
		_target_pos = global_position + away * randf_range(25.0, 40.0)
		_target_pos.y = SIDEWALK_HEIGHT + 0.5


func _update_movement(delta: float) -> void:
	if _state == "flee" and _state_timer > FLEE_DURATION:
		_state = "walk"
		_state_timer = 0.0
		_pick_new_target()
		_animation_player.play("walk")

	var speed := FLEE_SPEED if _state == "flee" else WALK_SPEED
	var to_target: Vector3 = (_target_pos - global_position)
	to_target.y = 0.0
	var dist: float = to_target.length()

	if dist < 1.5:
		_pick_new_target()
		return

	var direction := to_target.normalized()
	var target_vel := direction * speed
	var blend := 1.0 - exp(-ACCELERATION * delta)
	velocity.x = lerpf(velocity.x, target_vel.x, blend)
	velocity.z = lerpf(velocity.z, target_vel.z, blend)

	# Rotar suavemente hacia la dirección de movimiento
	if target_vel.length() > 0.1:
		var target_angle := atan2(target_vel.x, target_vel.z)
		rotation.y = lerp_angle(rotation.y, target_angle, blend * 5.0)


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if _state == "dead":
		return

	_health -= amount
	if _health <= 0.0:
		die(impulse, from_player)
	elif _state == "walk":
		_start_flee()


func die(impulse: Vector3, from_player: bool) -> void:
	_state = "dead"
	_state_timer = 0.0
	_active = false

	# Soltar dinero físico
	var money_amount := randi_range(MONEY_DROP_MIN, MONEY_DROP_MAX)
	_drop_money(money_amount)

	# Desactivar modo personaje, activar ragdoll
	_disable_character_mode()
	_spawn_ragdoll(impulse)

	# Notificar al sistema de buscado si el jugador mató a un civil
	if from_player and is_instance_valid(_player_ref):
		GlobalSignals.emit_civilian_killed(_player_ref)


func _drop_money(amount: int) -> void:
	var money_scene = load("res://scenes/combat/money_pickup.tscn")
	if money_scene == null:
		return
	var money = money_scene.instantiate()
	money.initialize(amount)
	get_parent().add_child(money)
	money.global_position = global_position + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5))


func _disable_character_mode() -> void:
	set_physics_process(false)
	if _collision_shape:
		_collision_shape.disabled = true
	if _mesh_instance:
		_mesh_instance.visible = false
	collision_layer = 0
	collision_mask = 0


func _spawn_ragdoll(impulse: Vector3) -> void:
	var material: Material = null
	if _mesh_instance and _mesh_instance.has_method("get_body_material"):
		material = _mesh_instance.get_body_material()
	RagdollSpawner.spawn(get_parent(), global_transform, material, impulse)


func _enable_character_mode() -> void:
	set_physics_process(true)
	if _collision_shape:
		_collision_shape.disabled = false
	if _mesh_instance:
		_mesh_instance.visible = true
	collision_layer = 4
	collision_mask = 1
	_animation_player.play("walk")


func trigger_panic() -> void:
	if _state == "walk":
		_start_flee()


func get_state() -> String:
	return _state