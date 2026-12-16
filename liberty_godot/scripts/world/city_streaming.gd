extends Node3D
## Streaming de la ciudad grande alrededor de la cámara.
## - Anillo cercano: manzanas deterministas con colisión y occluders; la
##   geometría se funde en un MultiMesh por material compartido entre todas.
## - Segundo anillo: solo siluetas fundidas, sin colisión, desde dentro del
##   radio de detalle (tapa la ventana de carga) hasta el fondo de la cámara
##   lejana.
## - Descarga con histéresis; una manzana con jugador, coche o policía dentro
##   nunca se libera mientras quede al alcance del anillo. El núcleo 4 × 3 lo
##   sigue construyendo district_builder.

const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const CityGround := preload("res://scripts/world/city_ground.gd")
const StreetMarkings := preload("res://scripts/world/street_markings.gd")

## Tiempo de construcción de nodos por cuadro; al menos una manzana por cuadro.
const BUILD_BUDGET_US := 2000
## Distancia (m) por delante de la cámara que se prioriza al precargar.
const PREFETCH_AHEAD := 35.0

var _camera: Camera3D = null
var _center := Vector2i.ZERO
var _chunks: Dictionary = {}
var _pending: Array[Vector2i] = []
var _detail_root: Node3D
var _low_root: Node3D
var _detail_nodes: Dictionary = {}
var _low_nodes: Dictionary = {}
var _detail_cache: Dictionary = {}
var _low_cache: Dictionary = {}
var _actor_positions: Array[Vector3] = []
var _dirty := true


func _ready() -> void:
	CityGround.build(self)
	StreetMarkings.build(self)
	_detail_root = _make_root("Detail")
	_low_root = _make_root("Ring2")
	_camera = get_viewport().get_camera_3d()
	_center = CityConfig.chunk_at(_camera_position())
	# Carga inicial síncrona: el arranque enseña la ciudad ya completa en vez
	# de rellenarla a la vista durante el primer segundo.
	for key in _desired_detail():
		_spawn(key)
	_rebuild_detail()
	_rebuild_ring2()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_camera = cam
	var center := CityConfig.chunk_at(_camera_position())
	if center != _center:
		_center = center
		_refresh()
	_drain_pending()
	# Rehacer los lotes solo cuando la cola está vacía: así el coste se paga una
	# vez terminada la carga, no en cada uno de los cuadros que dura.
	if _dirty and _pending.is_empty():
		_rebuild_detail()


## Manzanas con detalle completo dentro del radio, las más urgentes primero:
## se precarga hacia donde mira la cámara.
func _desired_detail() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := int(ceil(CityConfig.DETAIL_RADIUS))
	for col in range(_center.x - reach, _center.x + reach + 1):
		for row in range(_center.y - reach, _center.y + reach + 1):
			if not CityConfig.in_bounds(col, row) or CityConfig.is_core(col, row) or CityConfig.is_harbor(col, row):
				continue
			var key := Vector2i(col, row)
			if Vector2(float(col - _center.x), float(row - _center.y)).length() \
					<= CityConfig.DETAIL_RADIUS:
				out.append(key)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _priority(a) < _priority(b))
	return out


func _priority(key: Vector2i) -> float:
	var target := _camera_position() + _forward_flat() * PREFETCH_AHEAD
	return CityConfig.block_center(key.x, key.y).distance_to(target)


## Al cambiar de manzana: encola lo que falta, libera lo lejano y rehace el
## segundo anillo.
func _refresh() -> void:
	_pending.clear()
	for key in _desired_detail():
		if not _chunks.has(key):
			_pending.append(key)
	_cache_actor_positions()
	var keep := CityConfig.DETAIL_RADIUS + CityConfig.DETAIL_KEEP
	for entry in _chunks.keys():
		var key: Vector2i = entry
		var dist := Vector2(float(key.x - _center.x),
			float(key.y - _center.y)).length()
		if dist <= keep or _has_actor_cached(key):
			continue
		var node := _chunks[key] as Node3D
		_chunks.erase(key)
		node.queue_free()
		_dirty = true
	_rebuild_ring2()


func _drain_pending() -> void:
	if _pending.is_empty():
		return
	var started := Time.get_ticks_usec()
	while not _pending.is_empty():
		var key: Vector2i = _pending.pop_front()
		if not _chunks.has(key) and not CityConfig.is_core(key.x, key.y):
			_spawn(key)
		if Time.get_ticks_usec() - started >= BUILD_BUDGET_US:
			break


func _spawn(key: Vector2i) -> void:
	if _chunks.has(key) or CityConfig.is_core(key.x, key.y):
		return
	_chunks[key] = ChunkBuilder.build_collision(key.x, key.y, self)
	_dirty = true


func _cache_actor_positions() -> void:
	_actor_positions.clear()
	var tree := get_tree()
	if tree == null:
		return
	for group in ["player", "player_vehicle", "vehicles", "police"]:
		for node in tree.get_nodes_in_group(group):
			if node is Node3D and is_instance_valid(node):
				_actor_positions.append((node as Node3D).global_position)


func _has_actor_cached(key: Vector2i) -> bool:
	var dist := Vector2(float(key.x - _center.x),
		float(key.y - _center.y)).length()
	if dist > CityConfig.LOW_RADIUS + 2.0:
		return false
	var center := CityConfig.block_center(key.x, key.y)
	var half := CityConfig.PITCH * 0.5
	for point in _actor_positions:
		if absf(point.x - center.x) <= half and absf(point.z - center.z) <= half:
			return true
	return false


func _has_actor(key: Vector2i) -> bool:
	_cache_actor_positions()
	return _has_actor_cached(key)


func _rebuild_detail() -> void:
	var batches: Dictionary = {}
	for entry in _chunks.keys():
		var key: Vector2i = entry
		ChunkBuilder.fill_batches(key.x, key.y, batches)
	_apply_batches(_detail_nodes, _detail_cache, _detail_root, batches, "Detail", true)
	_dirty = false


func _rebuild_ring2() -> void:
	var batches: Dictionary = {}
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if CityConfig.is_core(col, row) or CityConfig.is_harbor(col, row):
				continue
			var dist := Vector2(float(col - _center.x),
				float(row - _center.y)).length()
			# El anillo solapa el radio de detalle: cubre la ventana en que una
			# manzana ya entra en el detalle pero aún no se ha construido.
			if dist <= CityConfig.DETAIL_RADIUS - 1.0 \
					or dist > CityConfig.LOW_RADIUS:
				continue
			ChunkBuilder.fill_low_batches(col, row, batches)
	_apply_batches(_low_nodes, _low_cache, _low_root, batches, "Low", false)


## Vuelca los lotes en un MultiMeshInstance3D por material. Se reutiliza el
## nodo y su MultiMesh si existen, y se omite reconstruir cuando no cambió.
func _apply_batches(nodes: Dictionary, cache: Dictionary, root: Node3D,
		batches: Dictionary, prefix: String, shadows: bool) -> void:
	for material in batches:
		var transforms := batches[material] as Array
		if nodes.has(material) and cache.has(material) \
				and _same_transforms(cache[material] as Array, transforms):
			continue
		cache[material] = transforms.duplicate()
		if nodes.has(material):
			var existing := (nodes[material] as MultiMeshInstance3D).multimesh
			_fill_multimesh(existing, transforms)
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		multimesh.mesh = mesh
		_fill_multimesh(multimesh, transforms)
		var instance := MultiMeshInstance3D.new()
		instance.name = "%s_%d" % [prefix, nodes.size()]
		instance.multimesh = multimesh
		if not shadows:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)
		nodes[material] = instance
	for material in nodes.keys():
		if not batches.has(material):
			(nodes[material] as Node).queue_free()
			nodes.erase(material)
			cache.erase(material)


func _fill_multimesh(multimesh: MultiMesh, transforms: Array) -> void:
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])


func _same_transforms(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


func _make_root(root_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = root_name
	add_child(node)
	return node


func _camera_position() -> Vector3:
	if _camera != null and is_instance_valid(_camera):
		return _camera.global_position
	return Vector3(0.0, 2.0, 0.0)


func _forward_flat() -> Vector3:
	if _camera == null or not is_instance_valid(_camera):
		return Vector3(0.0, 0.0, -1.0)
	var forward := -(_camera.global_transform.basis.z)
	forward.y = 0.0
	return forward.normalized() if forward.length() > 0.01 \
		else Vector3(0.0, 0.0, -1.0)


## Estado público para las pruebas de streaming de la fase 2B.
func loaded_chunk_count() -> int:
	return _chunks.size()

func has_chunk(col: int, row: int) -> bool:
	return _chunks.has(Vector2i(col, row))

func center_chunk() -> Vector2i:
	return _center

## true cuando no queda nada por construir ni lotes pendientes de rehacer.
func is_settled() -> bool:
	return _pending.is_empty() and not _dirty
