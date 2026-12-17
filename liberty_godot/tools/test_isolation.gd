class_name TestIsolation
extends RefCounted
## Issue #41: aísla una prueba del tráfico y los peatones de fondo de la ciudad
## viva. La prueba excluye sus propios nodos con exclude(), llama a freeze() al
## empezar y en cada reintento de espera (es idempotente: solo congela lo que la
## ciudad haya generado después) y a release() en todas sus salidas.
## release_all() es la red de seguridad del runner entre suites.

const GROUPS: Array[StringName] = [&"vehicles", &"pedestrians"]

## Instancias con nodos congelados, para que release_all() no deje fugas.
static var _live: Array[TestIsolation] = []

var _tree: SceneTree = null
## instance_id -> true: nodos de la prueba que no se congelan, ni sus hijos.
var _excluded: Dictionary = {}
## Node -> [process_mode, collision_layer], con collision_layer -1 si no es CollisionObject3D.
var _saved: Dictionary = {}


func _init(tree: SceneTree) -> void:
	_tree = tree


## No congela este nodo ni nada que cuelgue de él (p. ej. los huesos del ragdoll).
func exclude(node: Node) -> void:
	if node != null:
		_excluded[node.get_instance_id()] = true


## Congela el tráfico y los peatones de fondo que aún no lo estén. Se salta los
## excluidos y los que ya estaban desactivados, para no restaurarlos mal después.
func freeze() -> void:
	if _tree == null:
		return
	for group: StringName in GROUPS:
		for node: Node in _tree.get_nodes_in_group(group):
			if _saved.has(node) or node.process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			if not _is_excluded(node):
				_freeze_node(node)
	if not _live.has(self):
		_live.append(self)


## Devuelve cada nodo congelado a su process_mode y capa originales. Los nodos
## liberados mientras tanto se ignoran.
func release() -> void:
	for key: Variant in _saved.keys():
		if is_instance_valid(key):
			_restore_node(key as Node, _saved[key] as Array)
	_saved.clear()
	_live.erase(self)


## Nodos que siguen congelados por esta instancia.
func frozen_count() -> int:
	var count := 0
	for key: Variant in _saved.keys():
		if is_instance_valid(key):
			count += 1
	return count


## Libera todas las instancias vivas. Devuelve cuántos nodos seguían
## congelados: el runner puede exigir 0 para detectar una suite que no liberó.
static func release_all() -> int:
	var leaked := 0
	for iso: TestIsolation in _live.duplicate():
		leaked += iso.frozen_count()
		iso.release()
	_live.clear()
	return leaked


func _is_excluded(node: Node) -> bool:
	var current: Node = node
	while current != null:
		if _excluded.has(current.get_instance_id()):
			return true
		current = current.get_parent()
	return false


func _freeze_node(node: Node) -> void:
	var layer := -1
	if node is CollisionObject3D:
		var body := node as CollisionObject3D
		layer = body.collision_layer
		body.collision_layer = 0
	_saved[node] = [node.process_mode, layer]
	node.process_mode = Node.PROCESS_MODE_DISABLED


func _restore_node(node: Node, state: Array) -> void:
	node.process_mode = state[0] as Node.ProcessMode
	var layer: int = state[1]
	if layer >= 0 and node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = layer
