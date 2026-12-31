extends Node
## Tiempo bala global: Q (o botón central del ratón) ralentiza el mundo a 0,35
## con un filtro desaturado mientras quede carga. La barra del HUD lee
## `charge`, al agotarse vuelve sola a velocidad normal.
## Autoload: Project Settings → Autoload → BulletTime

signal activated(is_active: bool)

const SLOW_SCALE := 0.35
const DEATH_SCALE := 0.4
const DRAIN_PER_SECOND := 0.5
const RECHARGE_PER_SECOND := 0.16
const MIN_CHARGE_TO_START := 0.15
const SATURATION := 0.35

var active := false
var charge := 1.0
var _death_slowmo := false
var _environment: Environment = null
var _saved_saturation := 1.0
var _saved_enabled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or GlobalSignals.is_ui_blocking() or GlobalSignals.is_player_dead:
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


func set_death_slowmo(enabled: bool) -> void:
	if enabled:
		_death_slowmo = true
		_set_active(false)
	else:
		_death_slowmo = false
	_apply_time_scale()


func reset_on_respawn() -> void:
	_death_slowmo = false
	_set_active(false)
	_apply_time_scale()


func _apply_time_scale() -> void:
	if _death_slowmo:
		Engine.time_scale = DEATH_SCALE
	elif active:
		Engine.time_scale = SLOW_SCALE
	else:
		Engine.time_scale = 1.0


func _set_active(value: bool) -> void:
	if value == active:
		return
	if value and (not can_start() or GlobalSignals.is_player_dead or _death_slowmo):
		return
	active = value
	_apply_time_scale()
	_apply_filter(active)
	emit_signal("activated", active)


func _process(delta: float) -> void:
	if active and GlobalSignals.is_player_dead:
		_set_active(false)
	# delta llega escalado por time_scale, la carga debe correr en tiempo real.
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	if active:
		charge = maxf(charge - DRAIN_PER_SECOND * real_delta, 0.0)
		if charge <= 0.0:
			_set_active(false)
	else:
		charge = minf(charge + RECHARGE_PER_SECOND * real_delta, 1.0)


## El entorno es de DayNight: solo se toca el ajuste de color, se toma el entorno
## vigente en cada activación y al salir se le devuelve tal como estaba.
func _apply_filter(on: bool) -> void:
	if on:
		var world_env := get_tree().get_first_node_in_group(&"world_environment") as WorldEnvironment
		_environment = null if world_env == null else world_env.environment
		if _environment != null:
			_saved_enabled = _environment.adjustment_enabled
			_saved_saturation = _environment.adjustment_saturation
			_environment.adjustment_enabled = true
			_environment.adjustment_saturation = SATURATION
	elif _environment != null:
		_environment.adjustment_enabled = _saved_enabled
		_environment.adjustment_saturation = _saved_saturation
		_environment = null


func _exit_tree() -> void:
	_death_slowmo = false
	active = false
	_apply_filter(false)
	Engine.time_scale = 1.0
