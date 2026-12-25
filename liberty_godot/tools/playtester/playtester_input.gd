class_name PlaytesterInput
extends RefCounted
## Teclado y ratón sintéticos del bot. El juego lee teclas físicas, no acciones
## del InputMap. Los eventos se crean una vez y se reutilizan en cada fotograma.

const KEYS := {
	&"forward": KEY_W, &"back": KEY_S, &"left": KEY_A, &"right": KEY_D,
	&"handbrake": KEY_SPACE, &"interact": KEY_E, &"cover": KEY_C,
	&"sprint": KEY_SHIFT,
}
const FIRE := &"fire"

var _down: Dictionary = {}
var _up: Dictionary = {}
## Estado propio: Input no refleja un evento hasta el fotograma siguiente.
var _held: Dictionary = {}
var _motion := InputEventMouseMotion.new()


func _init() -> void:
	for key_name: StringName in KEYS:
		_down[key_name] = _key_event(KEYS[key_name], true)
		_up[key_name] = _key_event(KEYS[key_name], false)
		_held[key_name] = false
	_down[FIRE] = _click_event(true)
	_up[FIRE] = _click_event(false)
	_held[FIRE] = false


func _key_event(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	return event


func _click_event(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	return event


func held(key_name: StringName) -> bool:
	return _held[key_name]


func sync(key_name: StringName, want: bool) -> void:
	if _held[key_name] == want:
		return
	_held[key_name] = want
	Input.parse_input_event(_down[key_name] if want else _up[key_name])


## Una sola llamada por fotograma: el motor acumula el movimiento en este mismo evento.
func look(relative_x: float) -> void:
	_motion.relative = Vector2(relative_x, 0.0)
	Input.parse_input_event(_motion)


func release_all() -> void:
	for key_name: StringName in _held:
		sync(key_name, false)


## Al perder el foco, el motor ya suelta las teclas por su cuenta.
func forget() -> void:
	for key_name: StringName in _held:
		_held[key_name] = false
