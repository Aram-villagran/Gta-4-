extends Node
## Récords del jugador: tiempo sobrevivido con 5-6 estrellas, coches
## destruidos en una sesión, salto horizontal más largo y dinero máximo.
## Autoload: Project Settings → Autoload → RecordsManager

var save_path := "user://liberty_records.json"
## Claves fijas de las estadísticas en el orden en que se muestran.
const STAT_KEYS := ["survive_5_stars", "cars_destroyed", "longest_jump", "money_total"]
## Intervalo mínimo entre escrituras automáticas durante la partida.
const AUTOSAVE_INTERVAL := 5.0
## Estrellas a partir de las cuales cuenta el tiempo de supervivencia.
const HIGH_WANTED := 5

var _records: Dictionary = {}
## Récords de la sesión (no persistidos hasta batir la marca guardada).
var _session_cars: int = 0
var _session_wanted_time: float = 0.0
## Hay una marca nueva pendiente de escribir en disco.
var _pending_save: bool = false
var _autosave_timer: float = 0.0
## Seguimiento del salto a pie.
var _player: CharacterBody3D = null
var _was_on_floor: bool = true
var _airborne: bool = false
var _jump_start := Vector3.ZERO
var _last_player_pos := Vector3.ZERO
var _has_last_pos: bool = false

const TELEPORT_DELTA_SQ := 36.0


func _ready() -> void:
	load_records()
	if not GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	if not GlobalSignals.enter_interior.is_connected(_on_interior_entered):
		GlobalSignals.enter_interior.connect(_on_interior_entered)
	if not GlobalSignals.exit_interior.is_connected(_reset_jump_state):
		GlobalSignals.exit_interior.connect(_reset_jump_state)
	if not GlobalSignals.player_respawned.is_connected(_reset_jump_state):
		GlobalSignals.player_respawned.connect(_reset_jump_state)


func _exit_tree() -> void:
	save()


func _process(delta: float) -> void:
	_autosave_timer += delta
	_track_wanted_time(delta)
	_track_money()
	_track_jump()
	if _pending_save and _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if save():
			_pending_save = false


## Carga el fichero de récords. Valida tipos numéricos, rellena las claves
## ausentes con 0.0 y tolera ficheros corruptos sin fallar.
func load_records() -> void:
	_records = _default_records()
	if not FileAccess.file_exists(save_path):
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for key in _records.keys():
		var value = parsed.get(key, 0.0)
		if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
			_records[key] = maxf(float(value), 0.0)


## Escribe los récords actuales en disco. Devuelve false si no se pudo abrir.
func save() -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_records, "\t"))
	file.close()
	return true


## Registra una marca si supera la anterior. Rechaza claves desconocidas.
func submit(stat: String, value: float) -> bool:
	if not _records.has(stat) or not is_finite(value):
		return false
	if value <= float(_records[stat]):
		return false
	_records[stat] = value
	save()
	return true


## Mejor marca guardada para una estadística (0.0 si la clave no existe).
func best(stat: String) -> float:
	return float(_records.get(stat, 0.0))


## Copia de todos los récords para consultarlos sin modificar el estado interno.
func all() -> Dictionary:
	return _records.duplicate()


## Borra el fichero y deja todas las marcas a 0.0.
func reset() -> void:
	_records = _default_records()
	_session_cars = 0
	_session_wanted_time = 0.0
	_autosave_timer = 0.0
	_pending_save = false
	_airborne = false
	_jump_start = Vector3.ZERO
	if _player != null and is_instance_valid(_player):
		_was_on_floor = _player.is_on_floor()
	else:
		_was_on_floor = true
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


## Nombres de las estadísticas en orden fijo.
func stats() -> Array:
	return STAT_KEYS.duplicate()


## Ruta del fichero de récords.
func path() -> String:
	return save_path


## Permite a las pruebas usar un fichero aparte y no borrar los récords reales.
func set_path(new_path: String) -> void:
	save_path = new_path
	load_records()


## Resumen legible en español para mostrar en la consola.
func summary() -> String:
	return "Récords: Código 5-6 %s | coches %d | salto %s m | dinero $%d" % [
		_format_seconds(best("survive_5_stars")),
		int(best("cars_destroyed")),
		"%.1f" % best("longest_jump"),
		int(best("money_total")),
	]


func _default_records() -> Dictionary:
	var records := {}
	for key in STAT_KEYS:
		records[key] = 0.0
	return records


func _format_seconds(seconds: float) -> String:
	if seconds >= 60.0:
		return "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]
	return "%.1f s" % seconds


## Acumula el tiempo seguido con 5-6 estrellas y actualiza la marca al vuelo.
func _track_wanted_time(delta: float) -> void:
	if WantedManager.stars >= HIGH_WANTED and not GlobalSignals.is_player_dead:
		_session_wanted_time += delta
		if _session_wanted_time > float(_records["survive_5_stars"]):
			_records["survive_5_stars"] = _session_wanted_time
			_pending_save = true
	else:
		_session_wanted_time = 0.0


## Sigue el máximo de dinero alcanzado en la sesión.
func _track_money() -> void:
	var current := float(GlobalMoney.money)
	if current > float(_records["money_total"]):
		_records["money_total"] = current
		_pending_save = true


## Detecta despegue y aterrizaje del jugador y mide la distancia horizontal.
func _track_jump() -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		_acquire_player()
		return
	var inactive: bool = not bool(_player.get(&"active")) or not _player.visible
	var dead: bool = GlobalSignals.is_player_dead \
		or (_player.has_method("is_dead") and bool(_player.is_dead()))
	if inactive or dead:
		_reset_jump_state()
		return
	var pos: Vector3 = _player.global_position
	if _has_last_pos and pos.distance_squared_to(_last_player_pos) > TELEPORT_DELTA_SQ:
		_reset_jump_state()
		_last_player_pos = pos
		_has_last_pos = true
		return
	_last_player_pos = pos
	_has_last_pos = true
	var on_floor := _player.is_on_floor()
	if _was_on_floor and not on_floor:
		_airborne = true
		_jump_start = pos
	elif _airborne and on_floor:
		_airborne = false
		var traveled := pos - _jump_start
		var distance := Vector2(traveled.x, traveled.z).length()
		if distance > float(_records["longest_jump"]):
			_records["longest_jump"] = distance
			_pending_save = true
	_was_on_floor = on_floor


func _on_interior_entered(_name: String) -> void:
	_reset_jump_state()


func _reset_jump_state() -> void:
	_airborne = false
	_jump_start = Vector3.ZERO
	_has_last_pos = false
	_was_on_floor = true if (_player == null or not is_instance_valid(_player)) \
		else _player.is_on_floor()


func _acquire_player() -> void:
	var candidate := get_tree().get_first_node_in_group("player")
	_player = candidate as CharacterBody3D
	_reset_jump_state()


func _on_vehicle_destroyed(_vehicle) -> void:
	_session_cars += 1
	if float(_session_cars) > float(_records["cars_destroyed"]):
		_records["cars_destroyed"] = float(_session_cars)
		save()
