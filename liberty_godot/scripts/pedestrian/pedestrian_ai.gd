extends CharacterBody3D
## Peatón civil con IA de navegación por aceras y física ragdoll al morir.
## Grupo: "pedestrians". Estados: walk, flee, downed, dead.

const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
const PedestrianNav := preload("res://scripts/pedestrian/pedestrian_nav.gd")
const PedestrianAnim := preload("res://scripts/pedestrian/pedestrian_anim.gd")
const PedAnimator := preload("res://scripts/pedestrian/ped_animator.gd")
const MeleeReactions := preload("res://scripts/combat/melee_reactions.gd")
const NpcTalk := preload("res://scripts/pedestrian/npc_talk.gd")
const VehicleImpact := preload("res://scripts/pedestrian/vehicle_impact.gd")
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

var _state := "walk"  # walk, flee, downed, dead
var _state_timer := 0.0
var _target_pos: Vector3 = Vector3.ZERO
var _wander_center: Vector3 = Vector3.ZERO
var _health := HEALTH
var _player_ref = null
var _active := true
var _collision_shape: CollisionShape3D = null
var _mesh_instance: Node3D = null
var _pk := PedKinematics.State.new()  # estado LOD de PedKinematics, sin metas

@onready var _animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("pedestrians")
	_collision_shape = $CollisionShape3D
	_mesh_instance = $Visual; NpcAppearance.apply(self)  # altura, complexión y colores por semilla
	PedestrianAnim.attach(_animation_player)
	PedAnimator.attach(self)  # dueño del rumbo, zancada, respiración y mirada
	_pick_wander_center()
	_pick_new_target()
	_animation_player.play("walk")


func _physics_process(delta: float) -> void:
	if not _active:
		return
	if has_meta(&"melee_t") and MeleeReactions.tick(self, delta): return  # golpe recibido
	if has_meta(&"talk_t") and NpcTalk.tick(self, delta): return  # charla con el jugador

	if not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player")

	if _state == "dead" or _state == "downed":
		_check_recycle()
		return

	_state_timer += delta
	_check_recycle()
	var alerta: bool = _state != "walk" or _health < HEALTH or not AiScheduler.has_focus()
	if AiScheduler.should_tick_far(get_instance_id(), global_position.distance_squared_to(AiScheduler.focus_pos()), alerta):
		_check_nearby_threats()
		_update_movement(AiScheduler.far_delta(delta) if AiScheduler.far_tick else delta)

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	# Sin move_and_slide este frame no hay colisiones nuevas que mirar.
	if PedKinematics.move(self, delta, _pk): _check_vehicle_impact()


## Atropello (vehicle_impact.gd): inconsciente y despedido, no muerto, para
## que las ambulancias tengan a quién reanimar.
func _check_vehicle_impact() -> void:
	var car := VehicleImpact.find_hit(self)
	if car != null and _state != "downed":
		knock_down(VehicleImpact.launch(car, self), car.is_in_group("player_vehicle"))


func _check_recycle() -> void:
	if _player_ref == null: return
	if global_position.distance_to(_player_ref.global_position) > RECYCLE_DISTANCE:
		_recycle()


func _recycle() -> void:
	if _state == "dead": queue_free(); return
	_pick_wander_center()
	_pick_new_target()
	global_position = _find_spawn_on_sidewalk()
	velocity = Vector3.ZERO
	_state = "walk"
	_state_timer = 0.0
	_health = HEALTH
	_active = true
	if _mesh_instance != null:
		_mesh_instance.rotation.x = 0.0
	_enable_character_mode()


func _find_spawn_on_sidewalk() -> Vector3:
	return PedestrianNav.spawn_on_sidewalk(_wander_center, get_world_3d())


func _pick_wander_center() -> void: _wander_center = PedestrianNav.pick_wander_center()
func _pick_new_target() -> void: _target_pos = PedestrianNav.pick_target(_wander_center)


func _check_nearby_threats() -> void:
	if _player_ref == null: return

	var to_player: Vector3 = _player_ref.global_position - global_position
	var dist: float = to_player.length()

	# Detectar disparos: si el jugador disparó recientemente (señal global)
	if dist < 35.0 and _state == "walk" and GlobalSignals.shots_fired_recently:
		_start_flee()

	if dist >= 12.0: return  # vehículos fuera de control: el rayo solo cuenta a < 12 m
	var space_state = get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.5, 0), _player_ref.global_position + Vector3(0, 0.5, 0))
	query.collision_mask = 2  # layer vehículos
	var result = space_state.intersect_ray(query)
	if result and result.collider.is_in_group("vehicles"):
		var vehicle = result.collider
		if vehicle.linear_velocity.length() * 3.6 > 30.0 and dist < 12.0:
			_start_flee()


func _start_flee() -> void:
	_state = "flee"
	_state_timer = 0.0
	_animation_player.play("run")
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

	if dist < 1.5: _pick_new_target(); return

	var direction := to_target.normalized()
	var target_vel := direction * speed
	var blend := 1.0 - exp(-ACCELERATION * delta)
	velocity.x = lerpf(velocity.x, target_vel.x, blend)
	velocity.z = lerpf(velocity.z, target_vel.z, blend)


## Atropello o porrazo: el peatón queda tendido e inconsciente hasta que un
## paramédico lo reanima. Un segundo golpe mientras está en el suelo sí lo mata.
func knock_down(impulse: Vector3 = Vector3.ZERO, by_player: bool = false) -> void:
	if _state == "dead" or _state == "downed" or not _active: return
	set_meta("player_hit", by_player)  # el testigo solo denuncia si fue el jugador
	_state = "downed"
	_state_timer = 0.0
	velocity = impulse if impulse.length() > 0.1 else Vector3.ZERO
	_animation_player.stop()
	if _mesh_instance != null:
		_mesh_instance.rotation.x = -PI * 0.5
	GlobalSignals.emit_pedestrian_down(self, global_position)


func revive() -> void:
	if _state != "downed": return
	_state = "walk"
	_state_timer = 0.0
	_health = HEALTH
	_active = true
	velocity = Vector3.ZERO
	if _mesh_instance != null:
		_mesh_instance.rotation.x = 0.0
	_animation_player.play("walk")
	_pick_new_target()
	GlobalSignals.emit_pedestrian_revived(self)


func is_downed() -> bool: return _state == "downed"


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if _state == "dead": return

	_health -= amount
	if _health <= 0.0:
		die(impulse, from_player)
	elif _state == "walk":
		_start_flee()


## Segundos que el nodo muerto sigue en escena (dura lo que su ragdoll).
const DEAD_FREE_TIME := 10.0

func die(impulse: Vector3, from_player: bool) -> void:
	_state = "dead"
	_state_timer = 0.0
	_active = false

	# Un rehén vive colgado del jugador: el ragdoll y el dinero deben quedar en
	# el mundo, no seguir al portador cuando este se mueve o conduce.
	_detach_from_holder()

	# Soltar dinero físico
	var money_amount := randi_range(MONEY_DROP_MIN, MONEY_DROP_MAX)
	_drop_money(money_amount)

	# Desactivar modo personaje, activar ragdoll
	_disable_character_mode()
	_spawn_ragdoll(impulse)
	# _disable_character_mode() apaga _physics_process, así que _recycle()
	# (que libera a los muertos) ya no corre: se libera al acabar el ragdoll.
	get_tree().create_timer(DEAD_FREE_TIME, false).timeout.connect(queue_free)

	# Notificar al sistema de buscado si el jugador mató a un civil
	if from_player and is_instance_valid(_player_ref):
		GlobalSignals.emit_civilian_killed(_player_ref)


func _drop_money(amount: int) -> void:
	var money_scene = load("res://scenes/combat/money_pickup.tscn")
	if money_scene == null:
		return
	var money = money_scene.instantiate()
	money.initialize(amount)
	_world_parent().add_child(money)
	money.global_position = global_position + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5))


## Nodo del mundo donde deben vivir el ragdoll y el dinero del cadáver.
func _world_parent() -> Node:
	if is_inside_tree():
		var scene := get_tree().current_scene
		if scene != null:
			return scene
	var parent := get_parent()
	return parent if parent != null else self


## El escudo humano reparenta al peatón bajo el jugador: al morir hay que
## devolverlo a la escena antes de crear ragdoll y dinero.
func _detach_from_holder() -> void:
	var world := _world_parent()
	if world == self or get_parent() == world:
		return
	reparent(world, true)


func _disable_character_mode() -> void:
	set_physics_process(false); _animation_player.stop()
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
	NpcAppearance.dress_ragdoll(self, RagdollSpawner.spawn(_world_parent(), global_transform, material, impulse, 10.0, get_meta(&"npc_female", -1), get_meta(&"npc_body", Vector2.ONE)))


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
	if _state == "walk": _start_flee()


func get_state() -> String:
	return _state