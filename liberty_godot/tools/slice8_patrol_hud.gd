extends RefCounted
## Rebanada 8, pasos [41d]: el HUD aguanta que el jugador conduzca un patrullero,
## que no tiene caja de cambios (drivetrain). Un Logger cuenta los errores que
## salgan de hud.gd mientras dura la prueba. También comprueba que la IA del
## patrullero no conduce mientras lo lleva el jugador ni tras bajarse.
## Slice8Checks encadena los pasos.

const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"


## Cuenta los errores de script cuyo origen sea el HUD.
class HudErrors extends Logger:
	var count := 0
	var last := ""

	func _log_error(_function: String, file: String, _line: int, code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if file.ends_with("ui/hud.gd"):
			count += 1
			last = code


var _tree: SceneTree = null
var _district: Node = null
var _player = null
var _check: Callable = Callable()
var _hud = null
var _patrol = null
var _errors := HudErrors.new()
var _start := Vector3.ZERO
var _rolling := 0.0


func setup(tree: SceneTree, district: Node, player, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_player = player
	_check = check_cb
	if _district != null:
		_hud = _district.get_node_or_null("HUD")


func board_step() -> void:
	print("[41d] HUD al conducir un patrullero sin caja de cambios")
	_check.call(_hud != null and _player != null, "el distrito tiene HUD y jugador")
	if _hud == null or _player == null:
		return
	OS.add_logger(_errors)
	_patrol = (load(PATROL_SCENE) as PackedScene).instantiate()
	_tree.root.add_child(_patrol)
	var side: Vector3 = _player.global_transform.basis.x
	_patrol.global_position = _player.global_position + Vector3(side.x, 0.0, side.z).normalized() * 3.0 + Vector3.UP * 0.5
	_patrol.set("_max_officers", 0)
	_check.call(_patrol.get(&"drivetrain") == null, "el patrullero no tiene drivetrain")
	_district.call("_enter_vehicle", _patrol)
	_start = _patrol.global_position
	_check.call(_hud._vehicle == _patrol and _hud._speed.visible and not _hud._gear.visible,
		"el HUD muestra la velocidad del patrullero y oculta la marcha")


func ride_step() -> void:
	if _patrol == null:
		return
	_check.call(_district.get("_vehicle") == _patrol, "el jugador conduce el patrullero")
	_check.call(String(_hud._speed.text).contains("km/h"), "el velocímetro sigue al patrullero (%s)" % _hud._speed.text)
	_check.call(_errors.count == 0, "conducir el patrullero no dispara errores en el HUD (%d %s)"
		% [_errors.count, _errors.last])
	_check.call(_patrol.get(&"controlled") == true and not _ai_ran(), "la IA del patrullero no conduce con el jugador al volante (%.2f m)" % _drift())
	_district.call("_exit_vehicle")


func exit_step() -> Variant:
	if _patrol == null:
		return null
	if _rolling > 0.0:
		return _roll_check()
	_check.call(_errors.count == 0 and _hud._vehicle == null and not _hud._gear.visible,
		"al bajar del patrullero el HUD vuelve a pie sin errores")
	_check.call(not bool(_player.call("is_boarding")), "el jugador termina de bajar del patrullero")
	_check.call(_patrol.get(&"controlled") != true and not _ai_ran() and _drift() < 1.5,
		"al bajar, el patrullero queda aparcado sin IA (%.2f m)" % _drift())
	OS.remove_logger(_errors)
	_patrol.sleeping = false
	_patrol.linear_velocity = -_patrol.global_transform.basis.z * 3.0
	_rolling = 1.5
	return &"retry"


## Con inercia al soltarlo, el patrullero sin conductor frena en vez de rodar libre.
func _roll_check() -> Variant:
	_rolling -= 0.1
	if _rolling > 0.0:
		return &"retry"
	var speed: float = _patrol.linear_velocity.length()
	_check.call(speed < 0.5 and not _ai_ran(), "el patrullero sin conductor se detiene solo (%.2f m/s)" % speed)
	_patrol.queue_free()
	_patrol = null
	_civil_gear()
	return null


func _civil_gear() -> void:
	# Contraste: un coche civil con caja de cambios sigue mostrando la marcha.
	var car = null
	for node in _tree.get_nodes_in_group("traffic"):
		if node.get(&"drivetrain") != null:
			car = node
			break
	if car == null:
		return
	_hud.set_vehicle(car)
	_hud._process(0.0)
	var gear := String(_hud._gear.text)
	_check.call(_hud._gear.visible and (gear.begins_with("Marcha") or gear.begins_with("R ")),
		"un coche civil sigue mostrando la marcha (%s)" % gear)
	_hud.set_vehicle(null)


## La IA toma al jugador como objetivo en su primer tick: si no lo tiene, no corrió.
func _ai_ran() -> bool:
	return is_instance_valid(_patrol.get(&"_player_ref"))


func _drift() -> float:
	var d: Vector3 = _patrol.global_position - _start
	return Vector2(d.x, d.z).length()
