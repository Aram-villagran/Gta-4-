extends RefCounted
## Aparta el tráfico ambiental mientras un test mide: con el proceso desactivado un
## coche sale del espacio físico, así que ni tapa un rayo ni empuja al jugador.
var _frozen: Array[Node] = []
var _still: Array[Node] = []
## Repetible: cada llamada suma los coches que la ciudad haya generado desde la anterior.
func freeze(tree: SceneTree, except: Node = null) -> void:
	PhysicsBubble.release(except)  # congelado a más de 55 m, subirse le devolvería la velocidad de crucero
	for node in tree.get_nodes_in_group(&"vehicles"):
		if node == except or node.process_mode == Node.PROCESS_MODE_DISABLED: continue
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_frozen.append(node)
## Duerme a los transeúntes y al clima ya presentes hasta thaw(): el disparo de un pandillero hostil o una
## tormenta espontánea harían huir al peatón de la prueba. Llamar antes de crear los propios.
func calm(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(&"pedestrians") + tree.get_nodes_in_group(&"weather_system"):
		if node.process_mode == Node.PROCESS_MODE_DISABLED: continue
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_frozen.append(node)
## Peatón que elige el juego sin que un transeúnte ambiental se cuele más cerca que el de la prueba.
func nearest_alone(tree: SceneTree, npc, player: Node3D, keep: Array[Node]) -> Node3D:
	for ped in tree.get_nodes_in_group(npc.GROUP) + tree.get_nodes_in_group(npc.FIGURANTS):
		if ped in keep or not ped.is_physics_processing(): continue
		ped.set_physics_process(false)
		_still.append(ped)
	return npc.nearest(player)
func thaw() -> void:
	for ped in _still:
		if is_instance_valid(ped) and ped.get("_state") != "dead": ped.set_physics_process(true)
	_still.clear()
	for node in _frozen:
		if is_instance_valid(node): node.process_mode = Node.PROCESS_MODE_INHERIT
	_frozen.clear()
