extends RefCounted
## Colisión del corredor: piso general y muros que nunca se descargan, y un anillo de
## cuerpos reciclados con las cajas de las celdas cercanas. Las cajas de una celda se
## crean por tandas con el cuerpo fuera del espacio, y entran a la simulación de un golpe.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")

const POOL := 24
const SHAPES_PER_FRAME := 48
const WALL_X := 748.0
const WALL_HEIGHT := 80.0
const WALL_THICK := 20.0
## Red de seguridad por debajo del fondo de la presa (-6) y del cauce (-5).
const DEEP_TOP := -8.0
const EMPTY := -1

var _space := RID()
var _bodies: Array[StaticBody3D] = []
## Índice de celda que ocupa cada cuerpo, y cuántos flotantes de sus cajas ya se crearon.
var _owner := PackedInt32Array()
var _done := PackedInt32Array()
var _shapes: Array[Array] = []
## Cuerpo que atiende a cada celda, o EMPTY.
var _slot_of := PackedInt32Array()
var _cells: Array[CellData] = []
var _fixed: Array[RID] = []


func _init(parent: Node3D, cells: Array[CellData], floor_boxes: PackedFloat32Array) -> void:
	_cells = cells
	_space = parent.get_world_3d().space
	_slot_of.resize(cells.size())
	_slot_of.fill(EMPTY)
	_owner.resize(POOL)
	_owner.fill(EMPTY)
	_done.resize(POOL)
	for i in POOL:
		_bodies.append(_body(parent, "Celda%d" % i))
		_shapes.append([])
		PhysicsServer3D.body_set_space(_bodies[i].get_rid(), RID())
	_add_boxes(_body(parent, "Piso"), floor_boxes, 0, floor_boxes.size(), _fixed)
	var walls := _walls()
	_add_boxes(_body(parent, "Limites"), walls, 0, walls.size(), _fixed)


func _body(parent: Node3D, title: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	return body


func _walls() -> PackedFloat32Array:
	var z0 := Map.ROW_MIN * Map.CELL
	var z1 := (Map.ROW_MAX + 1) * Map.CELL
	var mid := (z0 + z1) * 0.5
	var out := PackedFloat32Array([0.0, DEEP_TOP - 2.0, mid, 1600.0, 4.0, z1 - z0 + 100.0, 0.0])
	for side: float in [-1.0, 1.0]:
		var x := side * (WALL_X + WALL_THICK * 0.5)
		out.append_array([x, WALL_HEIGHT * 0.4, mid, WALL_THICK, WALL_HEIGHT, z1 - z0 + 100.0, 0.0])
	for z: float in [z0 + 2.0 - WALL_THICK * 0.5, z1 - 2.0 + WALL_THICK * 0.5]:
		out.append_array([0.0, WALL_HEIGHT * 0.4, z, 1600.0, WALL_HEIGHT, WALL_THICK, 0.0])
	return out


func want(cell: int) -> void:
	if _slot_of[cell] != EMPTY:
		return
	var slot := _owner.find(EMPTY)
	if slot == EMPTY:
		return
	_owner[slot] = cell
	_done[slot] = 0
	_slot_of[cell] = slot


func drop(cell: int) -> void:
	var slot := _slot_of[cell]
	if slot == EMPTY:
		return
	var body := _bodies[slot].get_rid()
	PhysicsServer3D.body_set_space(body, RID())
	PhysicsServer3D.body_clear_shapes(body)
	for shape: RID in _shapes[slot]:
		PhysicsServer3D.free_rid(shape)
	_shapes[slot].clear()
	_owner[slot] = EMPTY
	_slot_of[cell] = EMPTY


## Una tanda de cajas por llamada. Devuelve false cuando ya no queda nada pendiente.
func step() -> bool:
	for slot in POOL:
		if _owner[slot] != EMPTY and _done[slot] != EMPTY:
			_advance(slot, SHAPES_PER_FRAME)
			return true
	return false


func finish(cell: int) -> void:
	want(cell)
	var slot := _slot_of[cell]
	if slot != EMPTY and _done[slot] != EMPTY:
		_advance(slot, 1 << 20)


func is_ready(cell: int) -> bool:
	return _slot_of[cell] != EMPTY and _done[_slot_of[cell]] == EMPTY


func _advance(slot: int, count: int) -> void:
	var boxes := _cells[_owner[slot]].boxes
	var last := mini(_done[slot] + count * 7, boxes.size())
	_add_boxes(_bodies[slot], boxes, _done[slot], last, _shapes[slot])
	_done[slot] = last
	if last >= boxes.size():
		PhysicsServer3D.body_set_space(_bodies[slot].get_rid(), _space)
		_done[slot] = EMPTY


func _add_boxes(body: StaticBody3D, boxes: PackedFloat32Array, from: int, to: int, keep: Array) -> void:
	for i in range(from, to, 7):
		var shape := PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(shape, Vector3(boxes[i + 3], boxes[i + 4], boxes[i + 5]) * 0.5)
		PhysicsServer3D.body_add_shape(body.get_rid(), shape, Transform3D(
			Basis(Vector3.UP, boxes[i + 6]), Vector3(boxes[i], boxes[i + 1], boxes[i + 2])))
		keep.append(shape)


func free_all() -> void:
	for cell in _slot_of.size():
		drop(cell)
	for shape in _fixed:
		PhysicsServer3D.free_rid(shape)
	_fixed.clear()
