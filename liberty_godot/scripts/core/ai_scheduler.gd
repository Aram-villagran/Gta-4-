class_name AiScheduler
extends RefCounted
## Planificador compartido de IA: grilla espacial común, listas de grupo
## cacheadas por frame y reparto de ticks lejanos en BUCKETS cubetas.
## Se instala una vez por árbol: AiScheduler.install(get_tree()).
## Grilla: cada physics frame se actualiza la cubeta Engine.get_physics_frames()
## % BUCKETS (ids = get_instance_id()), así que una posición puede ir hasta
## BUCKETS physics frames por detrás. Los nodos nuevos se registran en el
## siguiente barrido (cada BUCKETS frames) y los que salen se borran al instante.
## Etiquetas: un nodo en varios grupos lleva solo el primer tag de TAGS que lo
## registró; por eso police va primero (una patrulla también en "traffic"
## responde a consultas &"police", no a &"traffic").

const SpatialGridScript := preload("res://scripts/core/spatial_grid.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")

## Radio (45 m al cuadrado) dentro del cual la IA corre a ritmo completo.
const NEAR_SQ := 2025.0
const BUCKETS := 4
const TAGS := [&"police", &"police_officers", &"traffic", &"pedestrians"]
## Tope de la memoria de cruces (RoadGraph es estático: el resultado no caduca).
const CROSSING_CACHE_MAX := 256

## Diagnóstico: ticks a ritmo completo (cerca, alerta o amenaza global),
## ticks lejanos ejecutados y ticks lejanos saltados.
static var ticks_near := 0
static var ticks_far_run := 0
static var ticks_far_skipped := 0
## true si el último should_tick_far() devolvió un tick lejano (1 de BUCKETS):
## quien integra tiempo en él usa far_delta() para no frenarse.
static var far_tick := false

static var _tree: SceneTree = null
static var _grid: RefCounted = null
static var _fast := false
## Registrados: id -> tag, y el mismo índice partido por cubeta (id -> tag).
static var _tags: Dictionary = {}
static var _buckets: Array = []
## Caché de grupos: group -> [clave de frame, Array].
static var _groups: Dictionary = {}
static var _focus_key := -1
static var _focus_pos := Vector3.ZERO
static var _has_focus := false
static var _player = null
static var _threat_key := -1
static var _threat := false
## La grilla solo responde tras su primer tick; antes, búsqueda lineal.
static var _ticked := false
static var _crossings: Dictionary = {}
static var _dead: Array[int] = []


## Instala el tick de la grilla. Idempotente por árbol; con otro árbol
## reinicia todo el estado (grilla nueva, cachés vacías).
static func install(tree: SceneTree) -> void:
	if tree == null or tree == _tree:
		return
	if is_instance_valid(_tree) and _tree.physics_frame.is_connected(_tick):
		_tree.physics_frame.disconnect(_tick)
	_tree = tree
	_reset()
	tree.physics_frame.connect(_tick)


## Grilla compartida (SpatialGrid, ids = get_instance_id()).
static func grid() -> RefCounted:
	if _grid == null:
		_reset()
	return _grid


## Nodos del grupo, cacheados por frame (physics y process con claves
## distintas). Sirve para cualquier grupo. NO mutar el Array devuelto: es
## compartido. Los nodos añadidos tras la primera consulta del frame no
## aparecen hasta el frame siguiente.
static func nodes(group: StringName) -> Array:
	var key := _frame_key()
	var entry = _groups.get(group)
	if entry != null and entry[0] == key:
		return entry[1]
	var tree := _get_tree()
	var list: Array = []
	if tree != null:
		list = tree.get_nodes_in_group(group)
	_groups[group] = [key, list]
	return list


## Nodos válidos de la grilla dentro del radio (plano XZ).
static func query_nodes(center: Vector3, radius: float,
		tag: StringName = &"") -> Array:
	var out: Array = []
	if not _ticked:  # sin instalar o sin primer tick: grupo completo, filtro XZ
		var r_sq := radius * radius
		for node in nodes(tag):
			if node is Node3D and Vector2(node.global_position.x - center.x,
					node.global_position.z - center.z).length_squared() <= r_sq:
				out.append(node)
		return out
	for id in grid().query_radius(center, radius, tag):
		var node = instance_from_id(id)
		if is_instance_valid(node):
			out.append(node)
	return out


static func count_in_radius(center: Vector3, radius: float,
		tag: StringName = &"") -> int:
	var g := grid()
	if _fast:
		return g.count_in_radius(center, radius, tag)
	return g.query_radius(center, radius, tag).size()


## Un nodo cualquiera dentro del radio (no necesariamente el más cercano),
## distinto de `exclude`; null si no hay ninguno.
static func first_in_radius(center: Vector3, radius: float,
		tag: StringName = &"", exclude: Node = null) -> Node:
	var g := grid()
	var exclude_id := exclude.get_instance_id() if is_instance_valid(exclude) else 0
	if _fast:
		var id: int = g.first_in_radius(center, radius, tag, exclude_id)
		var node = instance_from_id(id) if id != 0 else null
		if id == 0 or is_instance_valid(node):
			return node
	for id in g.query_radius(center, radius, tag):
		var node = instance_from_id(id)
		if id != exclude_id and is_instance_valid(node):
			return node
	return null


## ¿Debe correr la IA de esta entidad en este physics frame? Siempre si está
## cerca, en alerta o hay amenaza global (estrellas de búsqueda); si no, en
## 1 de cada BUCKETS frames, repartido por id.
static func should_tick_far(entity_id: int, dist_sq: float, alert := false) -> bool:
	far_tick = false
	if dist_sq <= NEAR_SQ or alert or _global_threat():
		ticks_near += 1
		return true
	if (Engine.get_physics_frames() + (entity_id & 0xFFFF)) % BUCKETS == 0:
		ticks_far_run += 1
		far_tick = true
		return true
	ticks_far_skipped += 1
	return false


## RoadGraph.nearest_crossing memorizado por punto exacto: el grafo es
## estático y la patrulla sin visión pregunta por el mismo _last_known.
static func nearest_crossing(point: Vector3) -> Vector3:
	var hit = _crossings.get(point)
	if hit == null:
		if _crossings.size() >= CROSSING_CACHE_MAX:
			_crossings.clear()
		hit = RoadGraph.nearest_crossing(point)
		_crossings[point] = hit
	return hit


## Delta acumulado para quien solo integra tiempo en sus ticks lejanos.
static func far_delta(delta: float) -> float:
	return delta * BUCKETS


## Posición del jugador (grupo "player") o de la cámara activa, por frame.
static func focus_pos() -> Vector3:
	_update_focus()
	return _focus_pos


static func has_focus() -> bool:
	_update_focus()
	return _has_focus


static func reset_counters() -> void:
	ticks_near = 0
	ticks_far_run = 0
	ticks_far_skipped = 0


## Copia de los contadores para diagnóstico: Script.get() no lee static var.
static func stats() -> Dictionary:
	return {"ticks_near": ticks_near, "ticks_far_run": ticks_far_run,
		"ticks_far_skipped": ticks_far_skipped}


## Physics frame: registra nodos nuevos y actualiza/purga una cubeta.
static func _tick() -> void:
	var g := grid()
	var bucket := Engine.get_physics_frames() % BUCKETS
	# Altas: barrido de grupos solo 1 de cada BUCKETS frames (y en el primero).
	var scan := bucket == 0 or not _ticked
	_ticked = true
	for tag in (TAGS if scan else []):
		for node in nodes(tag):
			if not (node is Node3D):
				continue
			var id: int = node.get_instance_id()
			if _tags.has(id):
				continue
			g.register(id, node.global_position, tag)
			_tags[id] = tag
			_buckets[_bucket_of(id)][id] = tag
			var on_exit := _on_exit.bind(id)
			if not node.tree_exiting.is_connected(on_exit):
				node.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)
	_dead.clear()
	var current: Dictionary = _buckets[bucket]
	for id in current:
		var node = instance_from_id(id)
		if not is_instance_valid(node) or not node.is_inside_tree() \
				or not node.is_in_group(current[id]):
			_dead.append(id)
		else:
			g.update_pos(id, node.global_position)
	for id in _dead:
		_unregister(id)


## tree_exiting (una sola vez): fuera de la grilla al instante.
static func _on_exit(id: int) -> void:
	_unregister(id)


static func _unregister(id: int) -> void:
	if not _tags.has(id):
		return
	_tags.erase(id)
	_buckets[_bucket_of(id)].erase(id)
	if _grid != null:
		_grid.unregister(id)


static func _bucket_of(id: int) -> int:
	return (id & 0xFFFF) % BUCKETS


static func _reset() -> void:
	_grid = SpatialGridScript.new()
	_fast = _grid.has_method(&"count_in_radius") and _grid.has_method(&"first_in_radius")
	_tags.clear()
	_buckets.clear()
	for i in BUCKETS:
		_buckets.append({})
	_groups.clear()
	_ticked = false
	_focus_key = -1
	_threat_key = -1
	_player = null


static func _get_tree() -> SceneTree:
	if is_instance_valid(_tree):
		return _tree
	return Engine.get_main_loop() as SceneTree


## Clave de caché: physics y process frames no se mezclan (bit bajo).
static func _frame_key() -> int:
	if Engine.is_in_physics_frame():
		return (Engine.get_physics_frames() << 1) | 1
	return Engine.get_process_frames() << 1


static func _update_focus() -> void:
	var key := _frame_key()
	if key == _focus_key:
		return
	_focus_key = key
	var tree := _get_tree()
	if tree == null:
		_has_focus = false
		return
	if not is_instance_valid(_player):
		_player = tree.get_first_node_in_group(&"player")
	_has_focus = is_instance_valid(_player) and _player is Node3D
	if _has_focus:
		_focus_pos = _player.global_position
		return
	var cam := tree.root.get_camera_3d()
	_has_focus = cam != null
	if _has_focus:
		_focus_pos = cam.global_position


## Amenaza global: WantedManager.stars > 0, cacheada por frame.
static func _global_threat() -> bool:
	var key := _frame_key()
	if key == _threat_key:
		return _threat
	_threat_key = key
	var tree := _get_tree()
	var wanted = tree.root.get_node_or_null(^"WantedManager") if tree != null else null
	var stars = wanted.get(&"stars") if wanted != null else null
	_threat = stars is int and stars > 0
	return _threat
