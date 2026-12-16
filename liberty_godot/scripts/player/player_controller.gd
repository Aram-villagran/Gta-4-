extends CharacterBody3D
## Peatón de 80 kg: caminar, correr y saltar a pie. Puerto de
## player_controller.cpp con paseo (1,84 m/s), carrera (9,0 m/s), salto
## (5,0 m/s) y gravedad del proyecto. El giro del cuerpo lo mueve el ratón.
## Incluye salud, chaleco antibalas y daño de combate.

## Paseo sin Shift: el clip Walk mide 0,92 m/s y su ciclo se escala 2× justo.
const WALK_SPEED := 1.84
const SPRINT_SPEED := 9.0
const COVER_SPEED := 1.2
const JUMP_VELOCITY := 5.0
const SWIM_SPEED := 3.5
const SWIM_SINK_SPEED := -0.8
const SWIM_IMPULSE := 3.0
const ACCELERATION := 12.0
const COVER_HEIGHT := 0.38
## Escalón máximo que se sube solo: banquetas de 0,18 m, bordes y umbrales.
const STEP_HEIGHT := 0.28
## Alcance del sondeo hacia delante desde el centro del cuerpo (radio 0,35 m).
const STEP_PROBE := 0.5
## Suavizado del ascenso: reparte la subida en varios fotogramas, sin tirones.
const STEP_SMOOTH := 18.0
## Del origen del cuerpo a los pies: media altura de la cápsula de 1,8 m.
const STEP_FEET := 0.9

const MouseLook := preload("res://scripts/player/mouse_look.gd")
const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
const VehicleBoarding := preload("res://scripts/player/vehicle_boarding.gd")
const PlayerStance := preload("res://scripts/player/player_stance.gd")
const PlayerAnim := preload("res://scripts/player/player_animation_driver.gd")
const PlayerAudio := preload("res://scripts/player/player_audio.gd")

const MAX_HEALTH := 100.0
const MAX_ARMOR := 100.0
const RESPAWN_DELAY := 3.0
const DEATH_SLOWMO := 2.5
const DEATH_TIME_SCALE := 0.4
const MEDICAL_FEE := 100
## La malla gira hacia la marcha según rapidez y apoyo (ver LocomotionGait).
const Gait := preload("res://scripts/player/locomotion_gait.gd")
const VISUAL_MIN_SPEED := 0.4

var active := true
var swimming := false
var health := MAX_HEALTH
var armor := 0.0
var shield = null
var _crouched := false
var _sprint := false
var _subiendo := false
var _escalon_y := 0.0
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
var _damage_reduction := 0.0
var _damage_reduction_time := 0.0

func _ready() -> void:
	add_to_group("player")
	_spawn_position = global_position
	_visual = get_node_or_null("Visual") as Node3D
	if _visual != null: _visual_base_y = _visual.position.y
	_boarding = VehicleBoarding.new(); _boarding.name = "VehicleBoarding"
	add_child(_boarding); _boarding.setup(self, _visual)
	_stance = PlayerStance.new(); add_child(_stance); _stance.setup(self, _visual, WALK_SPEED)
	_anim = PlayerAnim.new(); _anim.name = "AnimationDriver"
	add_child(_anim); _anim.setup(self, _visual); add_child(PlayerAudio.new())
	_weapon_system = _montar("WeaponSystem", "res://scripts/combat/weapon_system.gd")
	_montar("HumanShield", "res://scripts/combat/human_shield.gd"); _montar("MeleeCombat", "res://scripts/combat/melee_combat.gd")
	_montar("PlayerMelee", "res://scripts/player/player_melee.gd")  # golpes con las manos libres

## Arma, escudo humano y combate a puños: cada uno es un hijo con script propio.
func _montar(nombre: String, ruta: String) -> Node:
	var nodo := Node.new(); nodo.name = nombre; nodo.set_script(load(ruta))
	add_child(nodo); return nodo

func _physics_process(delta: float) -> void:
	if _damage_reduction_time > 0.0: _damage_reduction_time -= delta
	if _damage_reduction_time <= 0.0: _damage_reduction = 0.0; _damage_reduction_time = 0.0
	if not active or _dead or GlobalSignals.ui_blocking:
		return
	var swimming_now := swimming and not GlobalSignals.is_player_dead
	if not is_on_floor() and not swimming_now and not _subiendo:
		velocity.y -= _gravity * delta

	var direction := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): direction.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): direction.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): direction.x += 1.0
	direction = (transform.basis * direction).normalized()

	# Sin Shift se pasea con el clip Walk; con Shift (salvo apuntar) se corre.
	_sprint = Input.is_physical_key_pressed(KEY_SHIFT) and not MouseLook.aiming \
		and not _crouched and not (_stance != null and _stance.crouching())
	var speed: float = _stance.speed() if _stance != null and _stance.crouching() else (
		COVER_SPEED if _crouched else (SPRINT_SPEED if _sprint else WALK_SPEED))
	# En el agua la velocidad es fija: ni el paseo ni el esprint la cambian.
	if swimming_now: speed = SWIM_SPEED
	var target: Vector3 = direction * speed
	var blend := 1.0 - exp(-ACCELERATION * delta)
	velocity.x = lerpf(velocity.x, target.x, blend)
	velocity.z = lerpf(velocity.z, target.z, blend)
	if swimming_now and Vector2(velocity.x, velocity.z).length() > SWIM_SPEED:
		var flat := Vector2(velocity.x, velocity.z).normalized() * SWIM_SPEED
		velocity.x = flat.x
		velocity.z = flat.y

	# Nadando no hay salto: flotación con Espacio para impulsarse hacia arriba.
	if swimming_now:
		velocity.y = lerpf(velocity.y, SWIM_SINK_SPEED, 0.08)
		if Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = minf(velocity.y + SWIM_IMPULSE, SWIM_IMPULSE)
	# Con los puños fuera, Espacio esquiva en lugar de saltar.
	elif is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE) \
			and not GlobalSignals.melee_mode:
		velocity.y = JUMP_VELOCITY

	move_and_slide()
	_subir_escalon(delta, direction)
	_update_visual(delta)

## Escalones bajos (banquetas de 0,18 m, bordes y umbrales): al chocar, mide el
## borde y sube el cuerpo con suavizado exponencial hasta quedar por encima.
func _subir_escalon(delta: float, dir: Vector3) -> void:
	if swimming or _dead or velocity.y > 0.5 or dir.length_squared() < 0.25 \
			or (not is_on_floor() and not _subiendo):
		_subiendo = false
		return
	if not _subiendo or absf(_escalon_y - global_position.y) > STEP_HEIGHT + 0.02:
		var subida := _altura_escalon(dir)
		_subiendo = subida > 0.0
		if not _subiendo: return
		_escalon_y = global_position.y + subida + 0.02
	# La altura se mantiene hasta que el suelo quede bajo los pies: así el cuerpo
	# avanza hasta pisar el escalón en vez de caer de nuevo al borde.
	global_position.y = lerpf(global_position.y, _escalon_y, 1.0 - exp(-STEP_SMOOTH * delta))
	velocity.y = maxf(velocity.y, 0.01)
	if global_position.y < _escalon_y - 0.02: return
	var pie := global_position + Vector3.UP * (0.05 - STEP_FEET)
	if _rayo(get_world_3d().direct_space_state, pie, pie - Vector3.UP * 0.2).is_empty():
		return
	_subiendo = false

## Altura del escalón que corta el paso, o 0 si no hay uno subible: un rayo a
## ras de pie halla el borde, otro por encima de STEP_HEIGHT descarta paredes
## altas y un tercero mide el suelo justo detrás. Solo cuerpos estáticos: ni
## coches, ni ragdolls, ni muebles.
func _altura_escalon(dir: Vector3) -> float:
	if not is_on_wall(): return 0.0
	var pies := global_position + Vector3.UP * (0.04 - STEP_FEET)
	var espacio := get_world_3d().direct_space_state
	var borde := _rayo(espacio, pies, pies + dir * STEP_PROBE)
	if borde.is_empty() or not (borde["collider"] is StaticBody3D): return 0.0
	var alto := pies + Vector3.UP * (STEP_HEIGHT + 0.02)
	if not _rayo(espacio, alto, alto + dir * STEP_PROBE).is_empty(): return 0.0
	var sonda: Vector3 = (borde["position"] as Vector3) + dir * 0.12
	var suelo := _rayo(espacio, sonda + Vector3.UP * (STEP_HEIGHT + 0.02),
		sonda - Vector3.UP * 0.06)
	if suelo.is_empty() or not (suelo["collider"] is StaticBody3D): return 0.0
	var subida := float((suelo["position"] as Vector3).y) - global_position.y + STEP_FEET
	return subida if subida >= 0.02 and subida <= STEP_HEIGHT else 0.0

## Rayo de sondeo con la máscara del cuerpo que ignora al propio jugador.
func _rayo(espacio: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return espacio.intersect_ray(
		PhysicsRayQueryParameters3D.create(a, b, collision_mask, [get_rid()]))
## La malla mira hacia -Z (de espaldas a la cámara) y se gira con suavidad
## hacia la dirección de marcha; al apuntar vuelve al frente de la cámara.
func _update_visual(delta: float) -> void:
	if _visual == null: return
	var target := 0.0; var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length() > VISUAL_MIN_SPEED \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var local_velocity: Vector3 = global_transform.basis.inverse() * horizontal
		target = atan2(-local_velocity.x, -local_velocity.z)
	_visual_yaw = lerp_angle(_visual_yaw, target, 1.0 - exp(-Gait.giro(horizontal.length(), is_on_floor()) * delta))
	_visual.rotation.y = _visual_yaw

func _unhandled_input(event: InputEvent) -> void:
	if not active or _dead: return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MouseLook.sensitivity())
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C: toggle_cover()
		elif event.physical_keycode == KEY_CTRL: toggle_crouch()

## Cobertura: el jugador se agacha, va más lento y la cámara baja con él.
func toggle_cover() -> void:
	_crouched = not _crouched
	if _visual != null:
		_visual.position.y = _visual_base_y - (COVER_HEIGHT if _crouched else 0.0)
		if _visual.has_method("set_crouched"): _visual.call("set_crouched", _crouched)
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_crouched"): rig.set_crouched(_crouched)

func is_in_cover() -> bool: return _crouched
func board_vehicle(vehicle) -> void: _subiendo = false; _boarding.board(vehicle)
func leave_vehicle(vehicle) -> void: _boarding.leave(vehicle)
func is_boarding() -> bool: return _boarding != null and _boarding.busy()
func toggle_crouch() -> void: if _stance != null: _stance.toggle()
func is_swimming() -> bool: return swimming
func set_shield(node) -> void: shield = node
func clear_shield() -> void: shield = null
## ¿Corriendo de verdad? El rig elige con esto entre Walk y Jog/Sprint. En el
## agua no hay clip de nado: la tabla de zancada mantiene el ciclo de las piernas.
func sprinting() -> bool: return _sprint or swimming

func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO,
		from_player: bool = false) -> void:
	if _dead: return
	if shield != null and is_instance_valid(shield):
		# El escudo absorbe el golpe de un tercero: el jugador no es el agresor,
		# así que no se le suma amenaza ni se llama al 911 por su rehén.
		shield.take_damage(amount, impulse, false)
		return
	amount *= 1.0 - _damage_reduction
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.5); armor -= absorbed; amount -= absorbed
	health -= amount
	var push := impulse.normalized() if impulse.length_squared() > 0.0001 \
		else Vector3.ZERO
	GlobalSignals.emit_player_damaged(amount, push)
	if health <= 0.0: _die(impulse)

func heal(amount: float) -> void: health = clampf(health + amount, 0.0, MAX_HEALTH)
func add_armor(amount: float) -> void: armor = clampf(armor + amount, 0.0, MAX_ARMOR)

## Resistencia temporal: `fraccion` se descuenta del daño antes de la armadura.
func add_damage_reduction(fraccion: float, segundos: float) -> void:
	if fraccion <= 0.0 or segundos <= 0.0: return
	_damage_reduction = clampf(maxf(_damage_reduction, fraccion), 0.0, 0.9)
	_damage_reduction_time = maxf(_damage_reduction_time, segundos)

func damage_reduction() -> float: return _damage_reduction

func _die(impulse: Vector3 = Vector3.ZERO) -> void:
	_dead = true; health = 0.0; clear_shield()
	# Sin control, sin colisión y con la malla oculta: el cuerpo visible pasa a
	# ser un ragdoll físico lanzado por el impacto o la explosión.
	active = false; set_collision_enabled(false); visible = false
	GlobalSignals.is_player_dead = true
	_spawn_death_ragdoll(impulse); Engine.time_scale = DEATH_TIME_SCALE
	# Temporizadores en tiempo real: la cámara lenta no debe alargarlos.
	get_tree().create_timer(DEATH_SLOWMO, true, false, true).timeout.connect(_end_death_slowmo)
	get_tree().create_timer(RESPAWN_DELAY, true, false, true).timeout.connect(_respawn)

func _spawn_death_ragdoll(impulse: Vector3) -> void:
	var material := StandardMaterial3D.new(); material.albedo_color = Color(0.24, 0.28, 0.42)
	var push: Vector3 = impulse * 0.35 + Vector3.UP * 2.0
	if push.length() > 12.0: push = push.normalized() * 12.0
	_ragdoll = RagdollSpawner.spawn(get_tree().root,
		Transform3D(Basis(), global_position + Vector3.UP * 0.9),
		material, push, DEATH_SLOWMO + RESPAWN_DELAY + 2.0, 0)
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target") and _ragdoll != null:
		rig.set_target(_ragdoll, false)

func _end_death_slowmo() -> void:
	var bullet = get_node_or_null("/root/BulletTime")
	Engine.time_scale = 0.35 if bullet != null and bool(bullet.get("active")) else 1.0

func _clear_ragdoll() -> void:
	if _ragdoll != null and is_instance_valid(_ragdoll): _ragdoll.queue_free()
	_ragdoll = null

## Reaparición en el hospital: 100 % de salud en el punto seguro de banqueta,
## cero estrellas y $100 de gastos médicos (sin bajar de $0).
func _respawn() -> void:
	if not is_inside_tree(): return
	# Un respawn pendiente no debe repetirse si el cuerpo ya revivió: ni
	# teletransporta ni vuelve a cobrar los gastos médicos.
	if not _dead:
		_clear_ragdoll(); return
	_clear_ragdoll()
	Engine.time_scale = 1.0
	global_position = _spawn_position
	velocity = Vector3.ZERO; visible = true; set_collision_enabled(true)
	revive()
	if WantedManager != null: WantedManager.set_stars(0)
	if GlobalMoney != null and GlobalMoney.money > 0:
		GlobalMoney.spend(mini(MEDICAL_FEE, GlobalMoney.money))
	GlobalSignals.is_player_dead = false
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target"): rig.set_target(self, false)

func revive() -> void:
	_dead = false; health = MAX_HEALTH; armor = 0.0; active = true; _subiendo = false

func is_dead() -> bool: return _dead

## Activa o desactiva el cuerpo sin borrar su estado de plataforma.
func set_collision_enabled(enabled: bool) -> void:
	collision_layer = 1 if enabled else 0; collision_mask = collision_layer
