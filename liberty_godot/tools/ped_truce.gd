extends Node
## Tregua de pandilleros y camorristas: mientras este nodo está en el árbol, el rol de
## ningún peatón se procesa (ni dispara ni pega), incluidos los que aparezcan después.
## Al salir del árbol cada rol sigue como estaba; el resto del daño no cambia.
## Si cuelga de una rebanada, se retira sola cuando esta termina.
## Se reconoce por el nombre "Roles": precargar su script rompe el arranque de la
## prueba, que compila antes de que existan los autoloads.
var _muted: Array[Node] = []


func _enter_tree() -> void:
	get_tree().node_added.connect(_mute)
	for ped in get_tree().get_nodes_in_group(&"pedestrians"):
		_mute(ped.get_node_or_null(^"Roles"))


func _process(_delta: float) -> void:
	var owner_slice := get_parent()
	if owner_slice.has_method(&"finished") and owner_slice.call(&"finished"):
		queue_free()


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_mute)
	for roles in _muted:
		if is_instance_valid(roles): roles.process_mode = Node.PROCESS_MODE_INHERIT
	_muted.clear()


func _mute(node: Node) -> void:
	if node != null and node.name == &"Roles" and node.process_mode != Node.PROCESS_MODE_DISABLED:
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_muted.append(node)
