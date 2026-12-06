extends Node
## Tiempo bala global: Q (o botón central del ratón) ralentiza el mundo a 0,35
## con un filtro desaturado mientras quede carga. La barra del HUD lee
## `charge`; al agotarse vuelve sola a velocidad normal.
## Autoload: Project Settings → Autoload → BulletTime

signal activated(is_active: bool)

const SLOW_SCALE := 0.35
const DRAIN_PER_SECOND := 0.5
const RECHARGE_PER_SECOND := 0.16
const MIN_CHARGE_TO_START := 0.15
const SATURATION := 0.35

var active := false
var charge := 1.0
var _environment: Environment = null
var _saved_saturation := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or GlobalSignals.ui_blocking:
		return
	var toggle := false
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_Q:
		toggle = true
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_MIDDLE:
		toggle = true
	if toggle:
		toggle_active()


func toggle_active() -> void:
	_set_active(not active)


func can_start() -> bool:
	return charge >= MIN_CHARGE_TO_START


func _set_active(value: bool) -> void:
	if value == active:
		return
	if value and not can_start():
		return
	active = value
	Engine.time_scale = SLOW_SCALE if active else 1.0
	_apply_filter(active)
	emit_signal("activated", active)


func _process(delta: float) -> void:
	# delta llega escalado por time_scale; la carga debe correr en tiempo real.
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	if active:
		charge = maxf(charge - DRAIN_PER_SECOND * real_delta, 0.0)
		if charge <= 0.0:
			_set_active(false)
	else:
		charge = minf(charge + RECHARGE_PER_SECOND * real_delta, 1.0)


func _apply_filter(on: bool) -> void:
	if _environment == null:
		var world_env := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if world_env != null and world_env.environment != null:
			_environment = world_env.environment
			_saved_saturation = _environment.adjustment_saturation
	if _environment == null:
		return
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = SATURATION if on else _saved_saturation


func _exit_tree() -> void:
	Engine.time_scale = 1.0
