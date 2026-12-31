extends CharacterBody3D
## Peatón civil con IA de navegación por aceras y física ragdoll al morir.
## Grupo: "pedestrians". Estados: walk, flee, downed, dead.

const PedestrianDeath := preload("res://scripts/pedestrian/pedestrian_death.gd")
const PedestrianNav := preload("res://scripts/pedestrian/pedestrian_nav.gd")
const PedestrianAnim := preload("res://scripts/pedestrian/pedestrian_anim.gd")
const PedAnimator := preload("res://scripts/pedestrian/ped_animator.gd")
const MeleeReactions := preload("res://scripts/combat/melee_reactions.gd")
const NpcTalk := preload("res://scripts/pedestrian/npc_talk.gd")
const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const VehicleImpact := preload("res://scripts/pedestrian/vehicle_impact.gd")
const WALK_SPEED := 2.2
const FLEE_SPEED := 6.5
const ACCELERATION := 8.0
const JUMP_VELOCITY := 4.5
const GRAVITY := 9.8
## IA
const FLEE_DURATION := 6.0
## Del suelo al centro del cuerpo.
const FOOT_TO_CENTER := 0.92
## A menos de esto nadie aparece, ni siquiera fuera de la vista.
const APPEAR_NEAR := 20.0
## Sin llegar en este tiempo hay algo en medio: cambia de destino.
const WALK_LIMIT := 30.0
const WALK_PACE := 0.92
const HEALTH := 25.0
const MONEY_DROP_MIN := 5
const MONEY_DROP_MAX := 40

var _state := "walk"  # walk, flee, downed, dead
var _state_timer := 0.0
var _target_pos: Vector3 = Vector3.ZERO
## Muerto y con su ragdoll ya retirado: puede volver a la reserva.
var _buried := false
var _health := HEALTH
var _player_ref = null
var _active := true
var _walk_speed := WALK_SPEED  # paso según el oficio del barrio (NpcAppearance)
var _collision_shape: CollisionShape3D = null
var _mesh_instance: Node3D = null
var _pk := PedKinematics.State.new()  # estado LOD de PedKinematics, sin metas

@onready var _animation_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	add_to_group("pedestrians")
	_collision_shape = $CollisionShape3D
	_mesh_instance = $Visual
	NpcAppearance.apply(self)  # altura, complexión y colores por semilla
	PedestrianAnim.attach(_animation_player)
	PedAnimator.attach(self)  # dueño del rumbo, zancada, respiración y mirada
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
		return

	_state_timer += delta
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


## Lo devuelve a la calle en una banqueta del anillo de peatones, sano y andando.
## false si no hay sitio o si su cuerpo sigue tendido.
func relocate(focus: Vector3, camera: Camera3D) -> bool:
	if _state == "dead" and not _buried:
		return false
	var spot := PedestrianNav.spot_near(focus, APPEAR_NEAR, SimLevels.RADIO_PEATON - 10.0, camera)
	if spot == Vector3.INF:
		return false
	global_position = spot + Vector3.UP * FOOT_TO_CENTER
	reset_physics_interpolation()
	NpcAppearance.refresh_district(self)
	_restore()
	_pick_new_target()
	# Sin este primer paso aparecería con los brazos en cruz.
	_advance_rig(WALK_PACE, randf())
	return true


func _restore() -> void:
	velocity = Vector3.ZERO
	_state = "walk"
	_state_timer = 0.0
	_health = HEALTH
	_active = true
	_buried = false
	for mark: StringName in [&"melee_t", &"talk_t", &"player_hit"]:
		remove_meta(mark)
	_mesh_instance.rotation.x = 0.0
	_enable_character_mode()


## Lo llama pedestrian_death.gd al retirar el ragdoll.
func bury() -> void:
	_buried = true


func is_buried() -> bool:
	return _buried


## Paso lejano que mueve sim_director.gd: camina por la banqueta sin física.
func far_step(delta: float, seen: bool) -> void:
	_state_timer += delta
	_update_movement(delta)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	global_position += flat * delta
	if flat.length_squared() > 0.04:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), 0.3)
	_mesh_instance.set_locomotion(flat.length(), true)
	if seen:
		_advance_rig(flat.length(), delta)


## A esta distancia rig_lod.gd ya no anima: el paso avanza aquí, al ritmo del anillo.
func _advance_rig(speed: float, delta: float) -> void:
	var tree := _mesh_instance.get(&"_tree") as AnimationTree
	if tree != null:
		tree.set(&"parameters/blend_position", clampf(speed / WALK_PACE - 1.0, -1.0, 0.0))
		tree.advance(delta)


func _pick_new_target() -> void:
	_target_pos = PedestrianNav.pick_target(global_position, velocity)
	_state_timer = 0.0


func _check_nearby_threats() -> void:
	if _player_ref == null: return

	var to_player: Vector3 = _player_ref.global_position - global_position
	var dist: float = to_player.length()

	# Detectar disparos recientes cerca del jugador, si el peatón llega a oírlos
	if dist < 35.0 and _state == "walk" and GlobalSignals.shots_fired_recently \
			and AcousticOcclusion.ear_hears(self, GlobalSignals.last_shot_position,
				AcousticOcclusion.shot_radius(GlobalSignals.last_shot_weapon)):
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


func _update_movement(delta: float) -> void:
	if _state == "flee" and _state_timer > FLEE_DURATION:
		_state = "walk"
		_pick_new_target()
		_animation_player.play("walk")

	var speed := FLEE_SPEED if _state == "flee" else _walk_speed
	var to_target: Vector3 = (_target_pos - global_position)
	to_target.y = 0.0
	var dist: float = to_target.length()

	if dist < 1.5 or (_state == "walk" and _state_timer > WALK_LIMIT):
		_pick_new_target()
		return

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


func die(impulse: Vector3, from_player: bool) -> void:
	_state = "dead"
	_state_timer = 0.0
	_active = false
	var valid_player: Node = _player_ref if is_instance_valid(_player_ref) else null
	PedestrianDeath.die(self, impulse, from_player, valid_player,
		_collision_shape, _mesh_instance, _animation_player,
		MONEY_DROP_MIN, MONEY_DROP_MAX)


func _enable_character_mode() -> void:
	PedestrianDeath.enable_character_mode(self, _collision_shape, _mesh_instance,
		_animation_player)


func trigger_panic() -> void:
	if _state == "walk": _start_flee()


func get_state() -> String:
	return _state
