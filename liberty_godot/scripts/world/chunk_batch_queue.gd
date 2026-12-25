extends RefCounted
## Lotes MultiMesh del streaming repartidos por celda XZ y rehechos poco a poco.
## Cada celda reúne varias manzanas y tiene un MultiMeshInstance3D por material,
## con su propio AABB: el frustum descarta las que quedan fuera de cámara. Al
## entrar o salir una manzana solo se rehace su celda, y step() reparte ese
## trabajo entre cuadros. Mientras tanto la celda conserva los lotes anteriores.

const CityConfig := preload("res://scripts/world/city_config.gd")

## Manzanas por lado de celda: equilibrio entre llamadas de dibujo y poda por
## cámara. Impar, para que el centro de la celda sea el de su manzana central.
const CELL_BLOCKS := 3
const NO_DEADLINE := 0x7FFFFFFFFFFFFFFF

var _root: Node3D
var _prefix: String
var _shadows: bool
## fill(col, row, batches): añade las cajas de una manzana por material.
var _fill: Callable
## celda -> {manzana: lotes ya calculados, o null si falta rellenarla}
var _cells: Dictionary = {}
## celda -> {material: MultiMeshInstance3D}
var _nodes: Dictionary = {}
var _dirty: Dictionary = {}
## manzana -> su celda: has() y remove() se consultan para todo el mapa.
var _cell_of_key: Dictionary = {}
var _meshes: Dictionary = {}


func _init(root: Node3D, prefix: String, shadows: bool, fill: Callable) -> void:
	_root = root
	_prefix = prefix
	_shadows = shadows
	_fill = fill


static func cell_of(key: Vector2i) -> Vector2i:
	return Vector2i(floori(float(key.x) / CELL_BLOCKS), floori(float(key.y) / CELL_BLOCKS))


func has(key: Vector2i) -> bool:
	return _cell_of_key.has(key)


func add(key: Vector2i) -> void:
	if has(key):
		return
	var cell := cell_of(key)
	_cell_of_key[key] = cell
	(_cells.get_or_add(cell, {}) as Dictionary)[key] = null
	_dirty[cell] = true


func remove(key: Vector2i) -> void:
	if not has(key):
		return
	var cell: Vector2i = _cell_of_key[key]
	_cell_of_key.erase(key)
	(_cells[cell] as Dictionary).erase(key)
	_dirty[cell] = true


func pending_cells() -> int:
	return _dirty.size()


## Procesa celdas pendientes, las más cercanas a `origin` primero, hasta agotar
## el plazo (µs de Time). Avanza al menos una manzana por llamada para no quedar
## bloqueada. Devuelve true cuando no queda nada.
func step(deadline: int, origin: Vector3) -> bool:
	while not _dirty.is_empty():
		var cell := _nearest_dirty(origin)
		if not _fill_cell(cell, deadline):
			return false
		_upload(cell)
		_dirty.erase(cell)
		if Time.get_ticks_usec() >= deadline:
			break
	return _dirty.is_empty()


func _nearest_dirty(origin: Vector3) -> Vector2i:
	var best := Vector2i.ZERO
	var best_dist := INF
	var flat := Vector3(origin.x, 0.0, origin.z)
	var middle := Vector2i.ONE * (CELL_BLOCKS >> 1)
	for cell: Vector2i in _dirty:
		var block := cell * CELL_BLOCKS + middle
		var dist := flat.distance_squared_to(CityConfig.block_center(block.x, block.y))
		if dist < best_dist:
			best_dist = dist
			best = cell
	return best


## Calcula las manzanas que faltan. Devuelve false si el plazo vence antes de
## poder volcar la celda: lo ya calculado se conserva para el cuadro siguiente.
func _fill_cell(cell: Vector2i, deadline: int) -> bool:
	var blocks: Dictionary = _cells[cell]
	for key: Vector2i in blocks:
		if blocks[key] != null:
			continue
		var batches: Dictionary = {}
		_fill.call(key.x, key.y, batches)
		blocks[key] = batches
		if Time.get_ticks_usec() >= deadline:
			return false
	return true


## Vuelca la celda reutilizando sus nodos y libera los materiales sin uso.
func _upload(cell: Vector2i) -> void:
	var merged: Dictionary = {}
	for batches: Dictionary in (_cells[cell] as Dictionary).values():
		for material in batches:
			(merged.get_or_add(material, []) as Array).append_array(batches[material])
	var nodes: Dictionary = _nodes.get_or_add(cell, {})
	for material in nodes.keys():
		if not merged.has(material):
			(nodes[material] as Node).queue_free()
			nodes.erase(material)
	for material in merged:
		if not nodes.has(material):
			nodes[material] = _make_instance(cell, material)
		var multimesh := (nodes[material] as MultiMeshInstance3D).multimesh
		var transforms: Array = merged[material]
		multimesh.instance_count = transforms.size()
		for i in transforms.size():
			multimesh.set_instance_transform(i, transforms[i])
	if merged.is_empty():
		_nodes.erase(cell)
		_cells.erase(cell)


## La clave del lote es el material de una caja unitaria o una malla ya hecha.
func _make_instance(cell: Vector2i, material: Resource) -> MultiMeshInstance3D:
	if material is Mesh:
		_meshes[material] = material
	elif not _meshes.has(material):
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		_meshes[material] = mesh
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _meshes[material]
	var instance := MultiMeshInstance3D.new()
	instance.name = "%s_c%d_%d_%d" % [_prefix, cell.x, cell.y, _meshes.keys().find(material)]
	instance.multimesh = multimesh
	if not _shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(instance)
	return instance
