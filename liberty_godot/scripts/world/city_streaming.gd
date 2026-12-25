extends Node3D
## Streaming de la ciudad grande alrededor de la cámara.
## - Anillo cercano: manzanas deterministas con colisión y occluders. La
##   geometría se funde en un MultiMesh por material y celda (chunk_batch_queue.gd).
## - Segundo anillo: solo siluetas fundidas, sin colisión, desde dentro del
##   radio de detalle (tapa la ventana de carga) hasta el fondo de la cámara
##   lejana.
## - Descarga con histéresis. Una manzana con jugador, coche o policía dentro
##   nunca se libera mientras quede al alcance del anillo. El núcleo 4 × 3 lo
##   sigue construyendo district_builder.

const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const ChunkBatchQueue := preload("res://scripts/world/chunk_batch_queue.gd")
const OuterPropBridge := preload("res://scripts/world/outer_prop_bridge.gd")
const CityGround := preload("res://scripts/world/city_ground.gd")
const SpeedBumpGrid := preload("res://scripts/world/speed_bump_grid.gd")
const StreetMarkings := preload("res://scripts/world/street_markings.gd")
const OuterPortals := preload("res://scripts/world/outer_portal_registry.gd")

## Tiempo por cuadro para colisiones y lotes juntos, al menos una manzana. La
## última pieza puede pasarse unos 800 µs: así el tope real queda en 2 ms.
const BUILD_BUDGET_US := 1200
## Distancia (m) por delante de la cámara que se prioriza al precargar.
const PREFETCH_AHEAD := 35.0

var _camera: Camera3D = null
var _center := Vector2i.ZERO
var _chunks: Dictionary = {}
var _pending: Array[Vector2i] = []
var _detail: ChunkBatchQueue
var _low: ChunkBatchQueue
var _actor_positions: Array[Vector3] = []


func _ready() -> void:
	CityGround.build(self)
	StreetMarkings.build(self)
	SpeedBumpGrid.build(self)
	_detail = ChunkBatchQueue.new(_make_root("Detail"), "Detail", true, ChunkBuilder.fill_batches)
	_low = ChunkBatchQueue.new(_make_root("Ring2"), "Low", false, ChunkBuilder.fill_low_batches)
	_camera = get_viewport().get_camera_3d()
	_center = CityConfig.chunk_at(_camera_position())
	# Carga inicial síncrona: el arranque enseña la ciudad ya completa en vez
	# de rellenarla a la vista durante el primer segundo.
	for key in _desired_detail():
		_spawn(key)
	_update_ring2()
	_drain_batches(ChunkBatchQueue.NO_DEADLINE)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_camera = cam
	var deadline := Time.get_ticks_usec() + BUILD_BUDGET_US
	var center := CityConfig.chunk_at(_camera_position())
	if center != _center:
		_center = center
		_refresh()
	if is_settled():
		return
	_drain_pending(deadline)
	# Las colisiones van primero. Los lotes usan el tiempo que sobre del cuadro.
	if _pending.is_empty() and Time.get_ticks_usec() < deadline:
		_drain_batches(deadline)


## Manzanas con detalle completo dentro del radio, sin ordenar.
func _desired_detail() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := int(ceil(CityConfig.DETAIL_RADIUS))
	for col in range(_center.x - reach, _center.x + reach + 1):
		for row in range(_center.y - reach, _center.y + reach + 1):
			if not CityConfig.in_bounds(col, row) or CityConfig.is_core(col, row) or CityConfig.is_harbor(col, row):
				continue
			if Vector2(float(col - _center.x), float(row - _center.y)).length() \
					<= CityConfig.DETAIL_RADIUS:
				out.append(Vector2i(col, row))
	return out


## Las más urgentes primero: se precarga hacia donde mira la cámara.
func _sort_pending() -> void:
	var target := _camera_position() + _forward_flat() * PREFETCH_AHEAD
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return CityConfig.block_center(a.x, a.y).distance_squared_to(target) \
			< CityConfig.block_center(b.x, b.y).distance_squared_to(target))


## Al cambiar de manzana: encola lo que falta, libera lo lejano y encola los
## cambios del segundo anillo.
func _refresh() -> void:
	_pending.clear()
	for key in _desired_detail():
		if not _chunks.has(key):
			_pending.append(key)
	_sort_pending()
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
		_detail.remove(key)
	_update_ring2()


func _drain_pending(deadline: int) -> void:
	while not _pending.is_empty():
		var key: Vector2i = _pending.pop_front()
		if not _chunks.has(key) and not CityConfig.is_core(key.x, key.y):
			_spawn(key)
		if Time.get_ticks_usec() >= deadline:
			break


func _spawn(key: Vector2i) -> void:
	if _chunks.has(key) or CityConfig.is_core(key.x, key.y):
		return
	_chunks[key] = ChunkBuilder.build_collision(key.x, key.y, self)
	OuterPropBridge.mount(_chunks[key], key.x, key.y)
	OuterPortals.attach(_chunks[key], key)
	_detail.add(key)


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


## El detalle cercano va antes que las siluetas del fondo.
func _drain_batches(deadline: int) -> void:
	if _detail.step(deadline, _camera_position()) and Time.get_ticks_usec() < deadline:
		_low.step(deadline, _camera_position())


## Encola solo las manzanas que entran o salen del segundo anillo.
func _update_ring2() -> void:
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			var key := Vector2i(col, row)
			var dist := Vector2(float(col - _center.x),
				float(row - _center.y)).length()
			# El anillo solapa el radio de detalle: cubre la ventana en que una
			# manzana ya entra en el detalle pero aún no se ha construido.
			var wanted := dist > CityConfig.DETAIL_RADIUS - 1.0 and dist <= CityConfig.LOW_RADIUS
			if wanted == _low.has(key):
				continue
			if not wanted:
				_low.remove(key)
			elif not CityConfig.is_core(col, row) and not CityConfig.is_harbor(col, row):
				_low.add(key)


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
	return _pending.is_empty() and _detail.pending_cells() + _low.pending_cells() == 0
