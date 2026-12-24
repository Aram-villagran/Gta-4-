extends RefCounted
## Aparta el tráfico ambiental mientras un test mide: con el proceso desactivado un
## coche sale del espacio físico, así que ni tapa un rayo ni empuja al jugador.
var _frozen: Array[Node] = []
## Repetible: cada llamada suma los coches que la ciudad haya generado desde la anterior.
func freeze(tree: SceneTree, except: Node = null) -> void:
	PhysicsBubble.release(except)  # congelado a más de 55 m, subirse le devolvería la velocidad de crucero
	for node in tree.get_nodes_in_group(&"vehicles"):
		if node == except or node.process_mode == Node.PROCESS_MODE_DISABLED: continue
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_frozen.append(node)
func thaw() -> void:
	for node in _frozen:
		if is_instance_valid(node): node.process_mode = Node.PROCESS_MODE_INHERIT
	_frozen.clear()
