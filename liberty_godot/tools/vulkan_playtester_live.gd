extends Node
## Bot de pruebas en la ciudad real: está presente pero apagado, y sus teclas
## sintéticas llegan de verdad al juego y se sueltan.

const Checks := preload("res://tools/vulkan_playtester_checks.gd")
const Keys := preload("res://tools/playtester/playtester_input.gd")

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[BOT] Bot de pruebas autónomo y vigilantes")
	var failures := Checks.run_all()
	_check.call(failures.is_empty(), "planificador, vigilantes y teclas del bot %s" % [failures])
	var warmup := Checks.warmup_failures()
	_check.call(warmup.is_empty(), "el arranque no cuenta en las estadísticas del bot %s" % [warmup])
	var spikes := Checks.spike_log_failures()
	_check.call(spikes.is_empty(), "los picos >33 ms quedan registrados y acotados %s" % [spikes])
	var bot := _district.find_child("AutoPlaytesterBot", true, false)
	_check.call(bot != null and not bot.is_processing() and bot.get(&"keys") == null,
		"el bot está en la ciudad y apagado sin --bot-qa")
	var keys := Keys.new()
	keys.sync(&"handbrake", true)
	await _tree.process_frame
	await _tree.process_frame
	_check.call(Input.is_physical_key_pressed(KEY_SPACE), "la tecla sintética llega al juego")
	keys.release_all()
	await _tree.process_frame
	await _tree.process_frame
	_check.call(not Input.is_physical_key_pressed(KEY_SPACE), "la tecla sintética se suelta")
	_done = true
