extends RefCounted
## Rebanada 8, pasos [41b]: manos libres (UNARMED) por defecto, teclas 1/2 y
## rueda del ratón. Slice8Checks los encadena con sus propias esperas. Sin
## preload de weapon_system.gd: la suite carga esto antes que los autoloads.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")

var _tree: SceneTree = null
var _player: Node = null
var _ws = null
var _check: Callable = Callable()


func setup(tree: SceneTree, player: Node, weapons, check_cb: Callable) -> void:
	_tree = tree; _player = player; _ws = weapons; _check = check_cb


## Un sistema de armas recién creado empieza con las manos libres; luego se
## empuña la pistola y se pulsa la tecla 1.
func default_step() -> void:
	print("[41b] Manos libres (UNARMED): por defecto, teclas 1/2 y rueda")
	if _ws == null:
		return
	var fresh: Node = _ws.get_script().new()
	_tree.root.add_child(fresh)
	_check.call(not fresh.is_armed() and fresh.current_slot() == WeaponSlots.UNARMED,
		"el sistema de armas empieza con las manos libres")
	fresh.queue_free()
	_ws._switch_weapon(WeaponDefs.PISTOL)
	_press(KEY_1, true)


func key_one_step() -> void:
	_press(KEY_1, false)
	if _ws == null:
		return
	_check.call(_ws.current_slot() == WeaponSlots.UNARMED and not _ws.is_armed()
		and not _pivot_visible(), "la tecla 1 deja las manos libres y oculta el arma")
	var ammo: int = _ws._weapons[_ws._current_weapon]["ammo_current"]
	_ws._fire_timer = 0.0
	_ws._try_fire()
	_check.call(_ws._weapons[_ws._current_weapon]["ammo_current"] == ammo,
		"con las manos libres el arma de fuego no dispara")
	_press(KEY_2, true)


func key_two_step() -> void:
	_press(KEY_2, false)
	if _ws == null:
		return
	_check.call(_ws.current_slot() == WeaponDefs.PISTOL and _ws.is_armed()
		and _pivot_visible(), "la tecla 2 empuña la pistola y se ve en la mano")
	var order: Array[int] = []
	for button in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = button
		wheel.pressed = true
		_ws._unhandled_input(wheel)
		order.append(_ws.current_slot())
	_check.call(order == [WeaponDefs.RIFLE, WeaponDefs.PISTOL, WeaponSlots.UNARMED],
		"la rueda recorre rifle → pistola → manos libres (%s)" % [order])


func _pivot_visible() -> bool:
	var pivot := _player.find_child("WeaponPivot", true, false) as Node3D
	return pivot != null and pivot.visible


func _press(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
