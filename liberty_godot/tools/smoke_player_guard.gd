extends RefCounted
## Blindaje del jugador en la suite: un refugio en alto para las pruebas que no
## miden daño y un aviso en el log cada vez que muere. No suma comprobaciones.

## En la misma vertical: el tráfico y el streaming no notan el traslado. A 60 m no
## llegan las explosiones (8 m) y el propio suelo tapa los disparos desde la calle.
const REFUGE_HEIGHT := 60.0
const FLOOR_SIZE := Vector3(20.0, 1.0, 20.0)
const FEET_OFFSET := 0.95

var _player = null
var _floor: StaticBody3D = null
var _previous := Vector3.ZERO


## Recuerda el último encabezado «[NNN] …» impreso: las suites no exponen su sección.
class SectionLogger extends Logger:
	static var section := "sin sección"

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[") and message.substr(1, 1).is_valid_int():
			section = message.get_slice("]", 0) + "]"


## Registra las muertes del jugador desde el arranque de la suite.
static func watch(tree: SceneTree) -> void:
	var signals: Node = tree.root.get_node_or_null("GlobalSignals")
	if signals != null:
		OS.add_logger(SectionLogger.new())
		signals.player_damaged.connect(_on_player_damaged.bind(tree))


## La señal sale dentro de take_damage, con la vida ya restada y antes de morir:
## la pila de llamadas señala al script que hizo el daño.
static func _on_player_damaged(amount: float, direction: Vector3, tree: SceneTree) -> void:
	var player = tree.get_first_node_in_group("player")
	if player == null or player.health > 0.0:
		return
	var suite := "escenario base"
	for slice in tree.get("_slices"):
		if not slice.finished():
			suite = slice.get_script().resource_path.get_file()
			break
	print("  AVISO muere el jugador: etapa %d, %s %s, pos %s, daño %.1f hacia %s, origen %s" % [
		tree.get("_stage"), suite, SectionLogger.section, player.global_position, amount, direction,
		_origin()])


static func _origin() -> String:
	var frames: PackedStringArray = []
	for trace in Engine.capture_script_backtraces():
		for i in trace.get_frame_count():
			var file := trace.get_frame_file(i).get_file()
			if file in ["smoke_player_guard.gd", "global_signals.gd", "player_controller.gd"]:
				continue
			frames.append("%s:%d %s" % [file, trace.get_frame_line(i), trace.get_frame_function(i)])
	return " < ".join(frames) if not frames.is_empty() else "desconocido"


## Repone la vida (revive por la vía del juego si hace falta), retira la búsqueda
## que dejó la prueba anterior (los agentes seguían disparando) y sube al jugador.
func shelter(tree: SceneTree, player) -> void:
	if player == null:
		return
	_player = player
	if player.is_dead():
		player._respawn()
	player.heal(player.MAX_HEALTH)
	tree.root.get_node("WantedManager").clear_wanted()
	_previous = player.global_position
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	_floor.add_child(shape)
	_floor.position = _previous + Vector3.UP * REFUGE_HEIGHT
	tree.root.add_child(_floor)
	player.velocity = Vector3.ZERO
	player.global_position = _floor.position + Vector3.UP * (FLOOR_SIZE.y * 0.5 + FEET_OFFSET)
	for _i in 3:
		await tree.physics_frame


## Devuelve al jugador a donde estaba: la rebanada siguiente espera ese estado.
func release() -> void:
	if _floor == null:
		return
	_player.global_position = _previous
	_player.velocity = Vector3.ZERO
	_floor.free()
