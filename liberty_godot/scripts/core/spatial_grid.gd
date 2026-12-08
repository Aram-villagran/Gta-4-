extends RefCounted
## Grilla espacial uniforme 2D para consultas de vecindad de la ciudad.
## El eje Y se ignora: calles, tráfico y peatones se planifican en el plano XZ.
## Todo el bucle caliente compara distancias al cuadrado, sin raíces.

const CELL_SIZE := 32.0

## Celdas ocupadas: Vector2i -> Array de ids.
var _cells: Dictionary = {}
## Estado por id: posición plana, celda actual y etiqueta.
var _pos: Dictionary = {}
var _cell: Dictionary = {}
var _tag: Dictionary = {}


## Vacía la grilla para reutilizarla entre fotogramas o escenarios.
func clear() -> void:
	_cells.clear()
	_pos.clear()
	_cell.clear()
	_tag.clear()


## Registra un id; si ya existía, actualiza posición y etiqueta.
func register(id: int, pos: Vector3, tag: StringName = &"") -> void:
	var flat := Vector2(pos.x, pos.z)
	_pos[id] = flat
	_tag[id] = tag
	if _cell.has(id):
		_move_cell(id, flat)
		return
	var cell := _cell_of(flat)
	_cell[id] = cell
	_bucket(cell).append(id)


## Mueve un id registrado; solo toca las listas si cambia de celda.
func update_pos(id: int, new_pos: Vector3) -> void:
	if not _pos.has(id):
		return
	var flat := Vector2(new_pos.x, new_pos.z)
	_pos[id] = flat
	_move_cell(id, flat)


## Elimina un id de su celda y de los índices.
func unregister(id: int) -> void:
	if not _pos.has(id):
		return
	var cell: Vector2i = _cell[id]
	var bucket: Array = _cells.get(cell, [])
	bucket.erase(id)
	if bucket.is_empty():
		_cells.erase(cell)
	_pos.erase(id)
	_cell.erase(id)
	_tag.erase(id)


## Consulta circular: recorre las celdas del AABB y filtra por distancia².
## `tag_filter` vacío devuelve todas las etiquetas.
func query_radius(center: Vector3, radius: float,
		tag_filter: StringName = &"") -> Array[int]:
	var out: Array[int] = []
	if radius <= 0.0:
		return out
	var flat := Vector2(center.x, center.z)
	var radius_sq := radius * radius
	var min_cell := _cell_of(flat - Vector2(radius, radius))
	var max_cell := _cell_of(flat + Vector2(radius, radius))
	for cx in range(min_cell.x, max_cell.x + 1):
		for cz in range(min_cell.y, max_cell.y + 1):
			var cell := Vector2i(cx, cz)
			if not _cells.has(cell):
				continue
			for id in _cells[cell]:
				if tag_filter != &"" and _tag.get(id, &"") != tag_filter:
					continue
				var point: Vector2 = _pos[id]
				if point.distance_squared_to(flat) <= radius_sq:
					out.append(id)
	return out


## Ids registrados; útil para diagnósticos y pruebas.
func count() -> int:
	return _pos.size()


## Celdas ocupadas; útil para medir la dispersión de la población.
func cell_count() -> int:
	return _cells.size()


func _cell_of(flat: Vector2) -> Vector2i:
	return Vector2i(floori(flat.x / CELL_SIZE), floori(flat.y / CELL_SIZE))


func _bucket(cell: Vector2i) -> Array:
	if not _cells.has(cell):
		_cells[cell] = []
	return _cells[cell]


func _move_cell(id: int, flat: Vector2) -> void:
	var cell := _cell_of(flat)
	var previous: Vector2i = _cell[id]
	if cell == previous:
		return
	var bucket: Array = _cells.get(previous, [])
	bucket.erase(id)
	if bucket.is_empty():
		_cells.erase(previous)
	_cell[id] = cell
	_bucket(cell).append(id)
