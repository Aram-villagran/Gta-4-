extends CharacterBody3D
## Peatón de 80 kg: caminar, correr y saltar a pie. Puerto de
## player_controller.cpp con paseo (1,84 m/s), carrera (9,0 m/s), salto
## (5,0 m/s) y gravedad del proyecto. El giro del cuerpo lo mueve el ratón.
## Incluye salud, chaleco antibalas y daño de combate.

const WALK_SPEED := 1.84
const SPRINT_SPEED := 9.0
const COVER_SPEED := 1.2
const JUMP_VELOCITY := 5.0
const SWIM_SPEED := 3.5
const SWIM_SINK_SPEED := -0.8
const SWIM_IMPULSE := 3.0
const ACCELERATION := 12.0
const COVER_HEIGHT := 0.38

const MouseLook := preload("res://scripts/player/mouse_look.gd")
const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
const VehicleBoarding := preload("res://scripts/player/vehicle_boarding.gd")
const PlayerStance := preload("res://scripts/player/player_stance.gd")
const PlayerAnim := preload("res://scripts/player/player_animation_driver.gd")
const PlayerAudio := preload("res://scripts/player/player_audio.gd")
const StepClimber := preload("res://scripts/player/step_climber.gd")
const Gait := preload("res://scripts/player/locomotion_gait.gd")

const MAX_HEALTH := 100.0
const MAX_ARMOR := 100.0
const RESPAWN_DELAY := 3.0
const DEATH_SLOWMO := 2.5
const DEATH_TIME_SCALE := 0.4
const MEDICAL_FEE := 100
const VISUAL_MIN_SPEED := 0.4

var active := true
var swimming := false
var health := MAX_HEALTH
var armor := 0.0
var shield = null
var _crouched := false
var _sprint := false
var _visual_base_y := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _dead := false
var _weapon_system: Node = null
var _spawn_position := Vector3.ZERO
var _visual: Node3D = null
var _visual_yaw := 0.0
var _ragdoll: Node3D = null
var _boarding: Node3D = null
var _stance: Node3D = null
var _anim: Node = null
var _climber: StepClimber = StepClimber.new()
var _damage_reduction := 0.0
var _damage_reduction_time := 0.0


func _ready() -> void:
	add_to_group("player")
	_spawn_position = global_position
	_visual = get_node_or_null("Visual") as Node3D
	if _visual != null:
		_visual_base_y = _visual.position.y
	_boarding = VehicleBoarding.new()
	_boarding.name = "VehicleBoarding"
	add_child(_boarding)
	_boarding.setup(self, _visual)
	_stance = PlayerStance.new()
	add_child(_stance)
	_stance.setup(self, _visual, WALK_SPEED)
	_anim = PlayerAnim.new()
	_anim.name = "AnimationDriver"
	add_child(_anim)
	_anim.setup(self, _visual)
	add_child(PlayerAudio.new())
	_weapon_system = _montar("WeaponSystem", "res://scripts/combat/weapon_system.gd")
	_montar("HumanShield", "res://scripts/combat/human_shield.gd")
	_montar("MeleeCombat", "res://scripts/combat/melee_combat.gd")
	_montar("PlayerMelee", "res://scripts/player/player_melee.gd")


## Arma, escudo humano y combate a puños: cada uno es un hijo con script propio.
func _montar(nombre: String, ruta: String) -> Node:
	var nodo := Node.new()
	nodo.name = nombre
	nodo.set_script(load(ruta))
	add_child(nodo)
	return nodo


func _physics_process(delta: float) -> void:
	if _damage_reduction_time > 0.0:
		_damage_reduction_time -= delta
	if _damage_reduction_time <= 0.0:
		_damage_reduction = 0.0
		_damage_reduction_time = 0.0
	if not active or _dead or GlobalSignals.is_ui_blocking():
		return
	var swimming_now := swimming and not GlobalSignals.is_player_dead
	var direction := _read_move_direction()
	_apply_movement(delta, direction, swimming_now)
	move_and_slide()
	_climber.step(self, delta, direction, swimming, _dead)
	_update_visual(delta)


func _read_move_direction() -> Vector3:
	var direction := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		direction.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		direction.z += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction.x += 1.0
	return (transform.basis * direction).normalized()


func _apply_movement(delta: float, direction: Vector3, swimming_now: bool) -> void:
	if not is_on_floor() and not swimming_now and not _climber._subiendo:
		velocity.y -= _gravity * delta
	_sprint = Input.is_physical_key_pressed(KEY_SHIFT) and not MouseLook.aiming \
		and not _crouched and not (_stance != null and _stance.crouching())
	var speed: float = _stance.speed() if _stance != null and _stance.crouching() else (
		COVER_SPEED if _crouched else (SPRINT_SPEED if _sprint else WALK_SPEED))
	if swimming_now:
		speed = SWIM_SPEED
	var target: Vector3 = direction * speed
	var blend := 1.0 - exp(-ACCELERATION * delta)
	velocity.x = lerpf(velocity.x, target.x, blend)
	velocity.z = lerpf(velocity.z, target.z, blend)
	if swimming_now and Vector2(velocity.x, velocity.z).length() > SWIM_SPEED:
		var flat := Vector2(velocity.x, velocity.z).normalized() * SWIM_SPEED
		velocity.x = flat.x
		velocity.z = flat.y
	if swimming_now:
		velocity.y = lerpf(velocity.y, SWIM_SINK_SPEED, 0.08)
		if Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = minf(velocity.y + SWIM_IMPULSE, SWIM_IMPULSE)
	elif is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE) \
			and not GlobalSignals.melee_mode:
		velocity.y = JUMP_VELOCITY


func _update_visual(delta: float) -> void:
	if _visual == null:
		return
	var target := 0.0
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length() > VISUAL_MIN_SPEED \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var local_velocity: Vector3 = global_transform.basis.inverse() * horizontal
		target = atan2(-local_velocity.x, -local_velocity.z)
	_visual_yaw = lerp_angle(_visual_yaw, target,
		1.0 - exp(-Gait.giro(horizontal.length(), is_on_floor()) * delta))
	_visual.rotation.y = _visual_yaw


func _unhandled_input(event: InputEvent) -> void:
	if not active or _dead or GlobalSignals.is_ui_blocking():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MouseLook.sensitivity())
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C:
			toggle_cover()
		elif event.physical_keycode == KEY_CTRL:
			toggle_crouch()


## Cobertura: el jugador se agacha, va más lento y la cámara baja con él.
func toggle_cover() -> void:
	_crouched = not _crouched
	if _visual != null:
		_visual.position.y = _visual_base_y - (COVER_HEIGHT if _crouched else 0.0)
		if _visual.has_method("set_crouched"):
			_visual.call("set_crouched", _crouched)
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_crouched"):
		rig.set_crouched(_crouched)


func is_in_cover() -> bool:
	return _crouched


func board_vehicle(vehicle) -> void:
	_climber.reset()
	_boarding.board(vehicle)


func leave_vehicle(vehicle) -> void:
	_boarding.leave(vehicle)


func is_boarding() -> bool:
	return _boarding != null and _boarding.busy()


func toggle_crouch() -> void:
	if _stance != null:
		_stance.toggle()


func is_swimming() -> bool:
	return swimming


func set_shield(node) -> void:
	shield = node


func clear_shield() -> void:
	shield = null


## ¿Corriendo de verdad? El rig elige con esto entre Walk y Jog/Sprint.
func sprinting() -> bool:
	return _sprint or swimming


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	if _dead:
		return
	if shield != null and is_instance_valid(shield):
		shield.take_damage(amount, impulse, false)
		return
	amount *= 1.0 - _damage_reduction
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.5)
		armor -= absorbed
		amount -= absorbed
	health -= amount
	var push := impulse.normalized() if impulse.length_squared() > 0.0001 \
		else Vector3.ZERO
	GlobalSignals.emit_player_damaged(amount, push)
	if health <= 0.0:
		_die(impulse)


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, MAX_HEALTH)


func add_armor(amount: float) -> void:
	armor = clampf(armor + amount, 0.0, MAX_ARMOR)


## Resistencia temporal: `fraccion` se descuenta del daño antes de la armadura.
func add_damage_reduction(fraccion: float, segundos: float) -> void:
	if fraccion <= 0.0 or segundos <= 0.0:
		return
	_damage_reduction = clampf(maxf(_damage_reduction, fraccion), 0.0, 0.9)
	_damage_reduction_time = maxf(_damage_reduction_time, segundos)


func damage_reduction() -> float:
	return _damage_reduction


func _die(impulse: Vector3 = Vector3.ZERO) -> void:
	_dead = true
	health = 0.0
	clear_shield()
	active = false
	set_collision_enabled(false)
	visible = false
	GlobalSignals.is_player_dead = true
	_spawn_death_ragdoll(impulse)
	var bullet := get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("set_death_slowmo"):
		bullet.set_death_slowmo(true)
	else:
		Engine.time_scale = DEATH_TIME_SCALE
	get_tree().create_timer(DEATH_SLOWMO, true, false, true).timeout.connect(_end_death_slowmo)
	get_tree().create_timer(RESPAWN_DELAY, true, false, true).timeout.connect(_respawn)


func _spawn_death_ragdoll(impulse: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.24, 0.28, 0.42)
	var push: Vector3 = impulse * 0.35 + Vector3.UP * 2.0
	if push.length() > 12.0:
		push = push.normalized() * 12.0
	_ragdoll = RagdollSpawner.spawn(get_tree().root,
		Transform3D(Basis(), global_position + Vector3.UP * 0.9),
		material, push, DEATH_SLOWMO + RESPAWN_DELAY + 2.0, 0)
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target") and _ragdoll != null:
		rig.set_target(_ragdoll, false)


func _end_death_slowmo() -> void:
	if not _dead:
		return
	var bullet := get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("set_death_slowmo"):
		bullet.set_death_slowmo(false)
	else:
		Engine.time_scale = 1.0


func _clear_ragdoll() -> void:
	if _ragdoll != null and is_instance_valid(_ragdoll):
		_ragdoll.queue_free()
	_ragdoll = null


## Reaparición en el hospital: 100 % de salud en el punto seguro de banqueta.
func _respawn() -> void:
	if not is_inside_tree():
		return
	if not _dead:
		_clear_ragdoll()
		return
	_clear_ragdoll()
	var bullet := get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("reset_on_respawn"):
		bullet.reset_on_respawn()
	else:
		Engine.time_scale = 1.0
	global_position = _spawn_position
	velocity = Vector3.ZERO
	visible = true
	set_collision_enabled(true)
	revive()
	if WantedManager != null:
		WantedManager.set_stars(0)
	if GlobalMoney != null and GlobalMoney.money > 0:
		GlobalMoney.spend(mini(MEDICAL_FEE, GlobalMoney.money))
	GlobalSignals.is_player_dead = false
	GlobalSignals.emit_player_respawned()
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target"):
		rig.set_target(self, false)


func revive() -> void:
	_dead = false
	health = MAX_HEALTH
	armor = 0.0
	active = true
	_climber.reset()


func is_dead() -> bool:
	return _dead


## Activa o desactiva el cuerpo sin borrar su estado de plataforma.
func set_collision_enabled(enabled: bool) -> void:
	collision_layer = 1 if enabled else 0
	collision_mask = collision_layer
