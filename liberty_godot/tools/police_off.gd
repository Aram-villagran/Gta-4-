extends RefCounted
## Retira a la policía de la escena de una prueba. Las patrullas y los agentes son de una reserva que
## se reutiliza: borrarlos dejaría al generador con referencias muertas, así que se mandan a descansar.
const PoliceReserve := preload("res://scripts/police/police_reserve.gd")


static func clear(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(&"police") + tree.get_nodes_in_group(&"police_officers"):
		var spawner := node.get_parent()
		if &"patrols" in spawner and node in spawner.patrols:
			spawner._rest(node)
		elif node is Node3D and node.has_meta(PoliceReserve.KIND):
			PoliceReserve.rest(node)
		else:
			node.queue_free()
