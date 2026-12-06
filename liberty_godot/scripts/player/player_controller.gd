extends CharacterBody3D
## Peatón de 80 kg: caminar, correr y saltar a pie. Puerto de
## player_controller.cpp con la misma velocidad (5,5 m/s), salto (5,0 m/s)
## y gravedad del proyecto. El giro del cuerpo lo mueve el ratón.
## Incluye salud, chaleco antibalas y daño de combate.

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.0
const JUMP_VELOCITY := 5.0
const ACCELERATION := 12.0
const MOUSE_SENSITIVITY := 0.0022

const MAX_HEALTH := 100.0
const MAX_ARMOR := 100.0
const RESPAWN_DELAY := 4.0

var active := true
var health := MAX_HEALTH
var armor := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _dead := false
var _weapon_system: Node = null
var _spawn_position := Vector3.ZERO


func _ready() -> void:
	add_to_group("player")
	_spawn_position = global_position
	_setup_weapon_system()


func _setup_weapon_system() -> void:
	_weapon_system = Node.new()
	_weapon_system.name = "WeaponSystem"
	_weapon_system.set_script(load("res://scripts/combat/weapon_system.gd"))
	add_child(_weapon_system)


func _physics_process(delta: float) -> void:
	if not active or _dead or GlobalSignals.ui_blocking:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var direction := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		direction.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		direction.z += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction.x += 1.0
	direction = (transform.basis * direction).normalized()

	var speed := SPRINT_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else WALK_SPEED
	var target := direction * speed
	var blend := 1.0 - exp(-ACCELERATION * delta)
	velocity.x = lerpf(velocity.x, target.x, blend)
	velocity.z = lerpf(velocity.z, target.z, blend)

	if is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VELOCITY

	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not active or _dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)


func take_damage(amount: float, _impulse: Vector3 = Vector3.ZERO, _from_player: bool = false) -> void:
	if _dead:
		return
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.5)
		armor -= absorbed
		amount -= absorbed
	health -= amount
	if health <= 0.0:
		_die()


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, MAX_HEALTH)


func add_armor(amount: float) -> void:
	armor = clampf(armor + amount, 0.0, MAX_ARMOR)


func _die() -> void:
	_dead = true
	health = 0.0
	# Desactivar el control y reaparecer en el punto inicial tras unos segundos
	active = false
	WantedManager.clear_wanted()
	var timer := get_tree().create_timer(RESPAWN_DELAY)
	timer.timeout.connect(_respawn)


func _respawn() -> void:
	if not is_inside_tree():
		return
	global_position = _spawn_position
	velocity = Vector3.ZERO
	revive()


func revive() -> void:
	_dead = false
	health = MAX_HEALTH
	armor = 0.0
	active = true


func is_dead() -> bool:
	return _dead


## Activa o desactiva el cuerpo sin borrar su estado de plataforma.
func set_collision_enabled(enabled: bool) -> void:
	collision_layer = 1 if enabled else 0
	collision_mask = 1 if enabled else 0