extends Node3D
## Hub de interacción de la Rebanada 7: busca el comercio o punto de interés
## más cercano del grupo "interactables" y delega en su get_prompt/interact.
## Los módulos deciden su propio radio de alcance y devuelven "" si el jugador
## está lejos, así que aquí solo se elige el más próximo con texto válido.

const GROUP := &"interactables"
## Un barrido sirve a get_prompt e interact durante este intervalo (~10 Hz).
const REFRESH_MS := 100
## La lista del grupo se cachea y solo se renueva cuando cambia su tamaño.
var _nodes: Array[Node] = []
var _count := -1
var _player = null
var _stamp := -REFRESH_MS
var _best: Node3D = null
var _best_text := ""


## Una sola pasada: sin arrays ni diccionarios temporales por barrido.
func _scan(player) -> void:
	_best = null
	_best_text = ""
	var best_distance := INF
	var count := get_tree().get_node_count_in_group(GROUP)
	if count != _count:
		_count = count
		_nodes = get_tree().get_nodes_in_group(GROUP)
	for node in _nodes:
		if not is_instance_valid(node) or not node is Node3D:
			_count = -1
			continue
		if not node.has_method("get_prompt") or not node.has_method("interact"):
			continue
		var text: String = node.get_prompt(player)
		if text == "":
			continue
		var distance: float = player.global_position.distance_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			_best = node
			_best_text = text


func _refresh(player) -> void:
	var now := Time.get_ticks_msec()
	if player == _player and now - _stamp < REFRESH_MS \
			and (_best == null or is_instance_valid(_best)):
		return
	_player = player
	_stamp = now
	_scan(player)


## Texto que debe mostrar el HUD, o "" si no hay nada al alcance.
func get_prompt(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	_refresh(player)
	return _best_text


## ¿La interacción activa necesita ir dentro de un vehículo? (carrera,
## aparcar en el piso franco, taller de mejoras). GameManager la prioriza
## sobre la salida del coche al pulsar E.
func active_requires_vehicle() -> bool:
	if _best == null or not is_instance_valid(_best):
		return false
	if not _best.has_method("requires_vehicle"):
		return false
	return bool(_best.requires_vehicle())


## Ejecuta la interacción más cercana y devuelve su mensaje.
func interact(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	_refresh(player)
	if _best == null or not is_instance_valid(_best):
		return ""
	return str(_best.interact(player))
