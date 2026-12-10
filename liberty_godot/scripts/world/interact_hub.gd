extends Node3D
## Hub de interacción de la Rebanada 7: busca el comercio o punto de interés
## más cercano del grupo "interactables" y delega en su get_prompt/interact.
## Los módulos deciden su propio radio de alcance y devuelven "" si el jugador
## está lejos, así que aquí solo se elige el más próximo con texto válido.

const GROUP := &"interactables"
## Se consulta cada frame: la lista del grupo se cachea y solo se renueva
## cuando cambia su tamaño, para no asignar un Array nuevo por frame.
var _nodes: Array[Node] = []
var _count := -1


func _candidate(player) -> Node3D:
	var best: Node3D = null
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
			best = node
	return best


## Texto que debe mostrar el HUD, o "" si no hay nada al alcance.
func prompt_for(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	var node := _candidate(player)
	return node.get_prompt(player) if node != null else ""


## Ejecuta la interacción más cercana y devuelve su mensaje.
func interact(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	var node := _candidate(player)
	if node == null:
		return ""
	return str(node.interact(player))
