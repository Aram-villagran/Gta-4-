extends Node
## Combate cuerpo a cuerpo del jugador: puños con combo de tres golpes y
## esquive lateral con Espacio. X alterna entre puños y armas; con los puños
## activos el sistema de armas deja de procesar entrada y disparos.
## Se añade como hijo del jugador con el nombre "MeleeCombat".

const PUNCH_RANGE := 2.2
const PUNCH_RADIUS := 1.0
const DAMAGE := [9, 10, 14]
const PUNCH_COOLDOWN := 0.35
const COMBO_WINDOW := 1.1
const DODGE_SPEED := 9.0
const DODGE_COOLDOWN := 0.8
const DODGE_TIME := 0.25

## Centro de la esfera de golpe: a la altura del puño y por delante del pecho.
const PUNCH_HEIGHT := 1.1
const PUNCH_LEAD := 1.4
## Empuje del golpe: horizontal hacia el objetivo más algo de elevación.
const PUSH_FORCE := 6.0
const PUSH_LIFT := 2.0
## Mundo, vehículos y peatones.
const HIT_MASK := 1 | 2 | 4

var _player = null
var _weapons = null
var _fists := false
var _combo := 0
var _has_punched := false
var _since_punch := 0.0
var _punch_cd := 0.0
var _dodge_cd := 0.0
var _dodge_time := 0.0


func _ready() -> void:
	_player = get_parent()
	if _player != null:
		_weapons = _player.get_node_or_null("WeaponSystem")
	set_process_unhandled_input(true)


func _process(delta: float) -> void:
	_punch_cd = maxf(_punch_cd - delta, 0.0)
	_dodge_cd = maxf(_dodge_cd - delta, 0.0)
	_dodge_time = maxf(_dodge_time - delta, 0.0)
	if _has_punched:
		_since_punch += delta


# --- Puños y armas ---------------------------------------------------------

## Alterna entre pelear a puños y usar el sistema de armas. Al entrar en modo
## puños se apaga la entrada de armas para que los clics no disparen.
func toggle_fists() -> void:
	_fists = not _fists
	if _fists:
		GlobalSignals.melee_mode = true
		GlobalSignals.emit_melee_toggled(true)
		_set_weapons_enabled(false)
		_combo = 0
		_has_punched = false
		_since_punch = 0.0
	else:
		_set_weapons_enabled(true)
		GlobalSignals.melee_mode = false
		GlobalSignals.emit_melee_toggled(false)


func is_fists() -> bool:
	return _fists


## Apaga o restaura el sistema de armas. Si aún no existía (el jugador lo crea
## en su _ready) se busca de nuevo para no quedarse sin referencia.
func _set_weapons_enabled(enabled: bool) -> void:
	if (_weapons == null or not is_instance_valid(_weapons)) \
			and _player != null and is_instance_valid(_player):
		_weapons = _player.get_node_or_null("WeaponSystem")
	if _weapons == null or not is_instance_valid(_weapons):
		return
	_weapons.set_process(enabled)
	_weapons.set_process_unhandled_input(enabled)


# --- Entrada ---------------------------------------------------------------

## X entra o sale de los puños en cualquier momento; los golpes y el esquive
## solo se leen mientras el modo puños está activo.
func _unhandled_input(event: InputEvent) -> void:
	if not _input_allowed():
		return
	if event is InputEventKey:
		_handle_key(event as InputEventKey)
	elif event is InputEventMouseButton and _fists:
		_handle_click(event as InputEventMouseButton)


func _input_allowed() -> bool:
	if GlobalSignals.ui_blocking or GlobalSignals.is_player_dead:
		return false
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return _can_act()


func _handle_key(key: InputEventKey) -> void:
	if not key.pressed or key.echo:
		return
	var code := key.physical_keycode
	if code == 0:
		code = key.keycode
	if code == KEY_X:
		toggle_fists()
		get_viewport().set_input_as_handled()
		return
	if not _fists:
		return
	if code == KEY_SPACE and dodge():
		get_viewport().set_input_as_handled()


func _handle_click(click: InputEventMouseButton) -> void:
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	punch()
	get_viewport().set_input_as_handled()


# --- Golpes ----------------------------------------------------------------

## Golpea la esfera situada delante del jugador y devuelve cuántos cuerpos
## alcanzó. Los golpes encadenados dentro de COMBO_WINDOW suben el daño;
## fuera de la ventana el combo vuelve al primero.
func punch() -> int:
	if _punch_cd > 0.0 or not _can_act() or not _player.is_inside_tree():
		return 0
	_advance_combo()
	_punch_cd = PUNCH_COOLDOWN
	var hits := 0
	for body in _bodies_in_front():
		if body.has_method("take_damage"):
			body.take_damage(DAMAGE[_combo], _push_impulse(body), true)
			hits += 1
	return hits


func _advance_combo() -> void:
	if _has_punched and _since_punch < COMBO_WINDOW:
		_combo = (_combo + 1) % DAMAGE.size()
	else:
		_combo = 0
	_has_punched = true
	_since_punch = 0.0


## Cuerpos únicos dentro de la esfera de golpe, sin el propio jugador.
func _bodies_in_front() -> Array:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = PUNCH_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), _punch_center())
	query.collision_mask = HIT_MASK
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var found: Array = []
	var seen := {}
	for result in space.intersect_shape(query, 16):
		var body = result.get("collider")
		if body == null or body == _player or not (body is Node3D):
			continue
		var id: int = body.get_instance_id()
		if seen.has(id):
			continue
		seen[id] = true
		if body.has_method("take_damage"):
			found.append(body)
	return found


func _punch_center() -> Vector3:
	var forward: Vector3 = -_player.global_transform.basis.z
	return _player.global_position + Vector3.UP * PUNCH_HEIGHT + forward * PUNCH_LEAD


## Impulso del golpe: empuja al objetivo desde el jugador y lo eleva un poco.
func _push_impulse(body) -> Vector3:
	var direction: Vector3 = body.global_position - _player.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = -_player.global_transform.basis.z
	return direction.normalized() * PUSH_FORCE + Vector3.UP * PUSH_LIFT


# --- Esquive ---------------------------------------------------------------

## Desplazamiento lateral con Espacio mientras se pelea a puños. Hacia la
## izquierda por defecto; con D se invierte hacia la derecha. La entrada solo
## llama a esta función en modo puños; como API respeta el estado del jugador.
func dodge() -> bool:
	if not _can_act():
		return false
	if _dodge_cd > 0.0 or _dodge_time > 0.0:
		return false
	var direction := -1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction = 1.0
	_player.velocity += _player.global_transform.basis.x * direction * DODGE_SPEED
	_player.velocity.y = maxf(_player.velocity.y, 0.0)
	_dodge_cd = DODGE_COOLDOWN
	_dodge_time = DODGE_TIME
	return true


func is_dodging() -> bool:
	return _dodge_time > 0.0


# --- Consultas para pruebas y HUD -----------------------------------------

func combo_index() -> int:
	return _combo


func punch_cooldown_ready() -> bool:
	return _punch_cd <= 0.0


func dodge_ready() -> bool:
	return _dodge_cd <= 0.0


## El jugador puede actuar: existe, está vivo y su cuerpo está activo. Si el
## cuerpo no declara "active" (doble de prueba) se considera activo.
func _can_act() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	if GlobalSignals.ui_blocking or GlobalSignals.is_player_dead:
		return false
	var active_flag = _player.get("active")
	return active_flag == null or bool(active_flag)
