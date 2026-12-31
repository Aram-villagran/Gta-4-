extends RefCounted
## Reserva de unidades policiales (oficiales, perros y puestos de control): se
## crean al cargar, se apagan bajo el mapa y se reutilizan, sin crear ni borrar
## en plena persecución. Apagadas no están en ningún grupo ni en la física.

const KIND := &"reserva"
const RESTING := &"en_reserva"
const GROUPS := &"grupos"
const BELOW := Vector3(0.0, -60.0, 0.0)


## Añade una unidad nueva bajo `parent` y la deja apagada.
static func add(parent: Node, unit: Node3D, kind: StringName) -> void:
	unit.set_meta(KIND, kind)
	unit.position = BELOW
	parent.add_child(unit)
	if unit.has_method(&"finish_now"):
		unit.finish_now()
	rest(unit)


## Una unidad apagada de esa clase, ya encendida, o null si están todas fuera.
static func take(parent: Node, kind: StringName) -> Node3D:
	for unit in parent.get_children():
		if unit.has_meta(RESTING) and unit.get_meta(KIND) == kind:
			wake(unit)
			return unit
	return null


## Fin del servicio: a la reserva si salió de ella, y si no, se libera.
static func leave(unit: Node3D) -> void:
	if unit.has_meta(KIND) and (not unit.has_method(&"usable") or unit.usable()):
		rest(unit)
	else:
		unit.queue_free()


static func is_resting(unit: Node) -> bool:
	return unit.has_meta(RESTING)


static func rest(unit: Node3D) -> void:
	if unit.has_meta(RESTING):
		return
	unit.set_meta(RESTING, true)
	unit.visible = false
	unit.process_mode = Node.PROCESS_MODE_DISABLED
	unit.position = BELOW
	_ungroup(unit)
	for child in unit.get_children():
		_ungroup(child)


static func wake(unit: Node3D) -> void:
	if not unit.has_meta(RESTING):
		return
	unit.remove_meta(RESTING)
	_regroup(unit)
	for child in unit.get_children():
		_regroup(child)
	unit.process_mode = Node.PROCESS_MODE_INHERIT
	unit.visible = true


static func _ungroup(node: Node) -> void:
	# Los grupos con guion bajo son internos del motor.
	var groups := node.get_groups().filter(
		func(group: StringName) -> bool: return not String(group).begins_with("_"))
	node.set_meta(GROUPS, groups)
	for group in groups:
		node.remove_from_group(group)


static func _regroup(node: Node) -> void:
	for group in node.get_meta(GROUPS, []):
		node.add_to_group(group)
