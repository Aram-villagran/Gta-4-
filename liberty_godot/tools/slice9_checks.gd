extends Node
## Rebanada 9: ciudad de 20 × 20 manzanas y streaming por chunks: carga inicial,
## radios de detalle y lejano, colisión y occluders, determinismo, cuadrícula,
## relevo de centro al mover al jugador y cobertura del callejero.
## Se ejecuta desde tools/slice2_smoke.gd tras la rebanada 8b.
const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")

## Tope de espera en milisegundos reales (la cámara suave necesita tiempo, no
## cuadros) y cuadros seguidos en settled antes de darla por buena.
const WAIT_MS := 20000
const STABLE_FRAMES := 3
## Calle horizontal z = -225, lejos del núcleo y sin edificios: su cámara cae
## en la manzana (-3, -3) o (-3, -4), nunca en el núcleo.
const FAR_POS := Vector3(-225.0, 1.0, -225.0)
const NO_CENTER := Vector2i(1 << 30, 1 << 30)

var _tree: SceneTree = null; var _check: Callable = Callable()
var _district: Node = null; var _stream: Node3D = null; var _player: Node3D = null
var _started := false; var _done := false
var _start_center := Vector2i.ZERO; var _start_count := 0
var _home_pos := Vector3.ZERO; var _home_center := Vector2i.ZERO
var _far_loaded: Array[Vector2i] = []

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree; _district = district; _check = check_cb
	_stream = district.get_node_or_null("CityStreaming") as Node3D
	_player = tree.get_first_node_in_group("player") as Node3D

func finished() -> bool:
	return _done

## Solo arranca cuando el runner avanza hasta esta rebanada: mover al jugador
## antes rompería las pruebas anteriores.
func advance(_delta: float) -> void:
	if _started or _check.is_null(): return
	_started = true
	_run()

func _run() -> void:
	if _stream == null:
		print("[50] CityStreaming presente y carga inicial")
		_check.call(false, "district_01.tscn monta el nodo CityStreaming")
		_done = true
		return
	await _check_initial()
	_check_radius(); _check_ring(); _check_occluders(); _check_determinism()
	_check_grid(); await _check_move(); _check_hysteresis()
	_check_road_graph(); _check_no_gaps()
	_done = true

func _check_initial() -> void:
	print("[50] CityStreaming presente y carga inicial")
	_check.call(_stream.has_method("is_settled") and _stream.has_method("has_chunk") \
		and _stream.has_method("loaded_chunk_count") and _stream.has_method("center_chunk"),
		"el nodo expone la API pública del streaming")
	var settled: bool = await _wait_stream("la carga inicial")
	_start_center = _stream.center_chunk()
	_start_count = _stream.loaded_chunk_count()
	_check.call(settled and _start_count >= 60,
		"settled con %d manzanas no-núcleo cargadas (mínimo 60)" % _start_count)
	_check.call(not bool(_stream.has_chunk(CityConfig.CORE_COL_MIN, CityConfig.CORE_ROW_MIN)),
		"el núcleo queda fuera del recuento (centro %s)" % _start_center)

## Espera a que no quede nada pendiente durante STABLE_FRAMES; con un `target`
## distinto de NO_CENTER exige además ese centro.
func _wait_stream(label: String, target := NO_CENTER) -> bool:
	var started := Time.get_ticks_msec()
	var stable := 0
	while Time.get_ticks_msec() - started < WAIT_MS:
		var ready: bool = bool(_stream.is_settled())
		if target != NO_CENTER:
			ready = ready and _stream.center_chunk() == target
		stable = stable + 1 if ready else 0
		if stable >= STABLE_FRAMES: return true
		await _tree.process_frame
	_check.call(false, "%s: sin settled%s en %d ms" % [label,
		"" if target == NO_CENTER else " en %s" % target, WAIT_MS])
	return false

func _check_radius() -> void:
	print("[51] has_chunk distingue dentro y fuera del radio de detalle")
	var center: Vector2i = _stream.center_chunk()
	var inside := _pick_offset(center, 2.0, CityConfig.DETAIL_RADIUS - 0.5, 4.0)
	var outside := _pick_offset(center,
		CityConfig.DETAIL_RADIUS + CityConfig.DETAIL_KEEP + 1.0, 9.0, 8.0)
	var ok_inside: bool = inside != NO_CENTER \
		and bool(_stream.has_chunk(inside.x, inside.y))
	var ok_outside: bool = outside != NO_CENTER \
		and not bool(_stream.has_chunk(outside.x, outside.y))
	_check.call(ok_inside, "carga %s a %.1f del centro %s" \
		% [inside, _key_distance(center, inside), center])
	_check.call(ok_outside, "no carga %s a %.1f del centro %s" \
		% [outside, _key_distance(center, outside), center])

## Manzana no-núcleo e interior con una distancia al centro en [mín, máx].
func _pick_offset(base: Vector2i, min_distance: float, max_distance: float,
		ideal: float) -> Vector2i:
	var best := NO_CENTER
	var best_score := INF
	var reach := int(ceil(max_distance))
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			var key := base + Vector2i(dx, dy)
			if not CityConfig.in_bounds(key.x, key.y) \
					or CityConfig.is_core(key.x, key.y) or CityConfig.is_harbor(key.x, key.y):
				continue
			var dist := Vector2(float(dx), float(dy)).length()
			if dist < min_distance or dist > max_distance:
				continue
			var score := absf(dist - ideal)
			if score < best_score:
				best_score = score
				best = key
	return best

func _key_distance(a: Vector2i, b: Vector2i) -> float:
	return Vector2(float(a.x - b.x), float(a.y - b.y)).length()
func _check_ring() -> void:
	print("[52] Anillo lejano sin colisión y detalle con Solid")
	var rings: Array[Node] = _stream.find_children("Ring2", "Node3D", true, false)
	_check.call(not rings.is_empty() and not rings[0].get_children().is_empty(),
		"Ring2 existe con sus siluetas fusionadas")
	var clean := not rings.is_empty()
	for ring in rings:
		clean = clean \
			and ring.find_children("*", "StaticBody3D", true, false).is_empty() \
			and ring.find_children("*", "CollisionShape3D", true, false).is_empty()
	_check.call(clean, "el anillo lejano no tiene cuerpos ni formas de colisión")
	var chunks := _detail_chunks()
	var solid := not chunks.is_empty()
	for chunk in chunks:
		var body := chunk.get_node_or_null("Solid") as StaticBody3D
		solid = solid and body != null \
			and not body.find_children("*", "CollisionShape3D", true, false).is_empty()
	_check.call(solid, "las %d manzanas de detalle traen Solid con colisión" % chunks.size())

func _check_occluders() -> void:
	print("[53] Occluders de caja en cada manzana de detalle")
	var chunks := _detail_chunks()
	var good := not chunks.is_empty()
	var total := 0
	for chunk in chunks:
		var occluders: Array[Node] = chunk.find_children(
			"*", "OccluderInstance3D", true, false)
		var valid := not occluders.is_empty()
		for node in occluders:
			valid = valid and (node as OccluderInstance3D).occluder is BoxOccluder3D
		total += occluders.size()
		good = good and valid
	_check.call(good, "%d manzanas con %d occluders de caja" % [chunks.size(), total])

## Cada manzana de detalle cuelga del streaming con el nombre Chunk_col_row;
## los nodos ya encolados para liberar no cuentan.
func _detail_chunks() -> Array[Node]:
	var out: Array[Node] = []
	for child in _stream.get_children():
		if not child.is_queued_for_deletion() and child is Node3D \
				and str(child.name).begins_with("Chunk_"):
			out.append(child)
	return out
func _check_determinism() -> void:
	print("[54] Determinismo de fill_batches y lots")
	var first: Dictionary = {}
	var second: Dictionary = {}
	ChunkBuilder.fill_batches(2, -3, first)
	ChunkBuilder.fill_batches(2, -3, second)
	var same := not first.is_empty() and first.size() == second.size()
	var transforms := 0
	for material in first:
		var a: Array = first[material]
		same = same and second.has(material) and a == (second[material] as Array)
		transforms += a.size()
	_check.call(same, "dos llamadas repiten %d transformaciones en %d materiales" \
		% [transforms, first.size()])
	var lots_a := ChunkBuilder.lots(2, -3)
	var lots_b := ChunkBuilder.lots(2, -3)
	var same_lots := lots_a.size() == lots_b.size() and not lots_a.is_empty()
	for i in lots_a.size():
		same_lots = same_lots \
			and float(lots_a[i]["height"]) == float(lots_b[i]["height"]) \
			and (lots_a[i]["size"] as Vector3) == (lots_b[i]["size"] as Vector3)
	_check.call(same_lots, "lots() repite las %d alturas en dos llamadas" % lots_a.size())
func _check_grid() -> void:
	print("[55] La cuadrícula de CityConfig cubre la ciudad")
	var pitch := CityConfig.PITCH
	var low_expected := Vector3(CityConfig.STREET_X0 + pitch * 0.5 \
		+ float(CityConfig.COLS_MIN) * pitch, 0.0,
		CityConfig.STREET_Z0 + pitch * 0.5 + float(CityConfig.ROWS_MIN) * pitch)
	var high_expected := Vector3(CityConfig.STREET_X0 + pitch * 0.5 \
		+ float(CityConfig.COLS_MAX) * pitch, 0.0,
		CityConfig.STREET_Z0 + pitch * 0.5 + float(CityConfig.ROWS_MAX) * pitch)
	var low := CityConfig.block_center(CityConfig.COLS_MIN, CityConfig.ROWS_MIN)
	var high := CityConfig.block_center(CityConfig.COLS_MAX, CityConfig.ROWS_MAX)
	_check.call(low.is_equal_approx(low_expected) and high.is_equal_approx(high_expected),
		"block_center(%d,%d)=%s y (%d,%d)=%s siguen la fórmula" % [
			CityConfig.COLS_MIN, CityConfig.ROWS_MIN, low,
			CityConfig.COLS_MAX, CityConfig.ROWS_MAX, high])
	var rect := CityConfig.ground_rect()
	var size := rect[0]
	var middle := rect[1]
	var margin := 10.0
	_check.call(low.x >= middle.x - size.x * 0.5 + margin \
		and low.x <= middle.x + size.x * 0.5 - margin \
		and low.z >= middle.z - size.z * 0.5 + margin \
		and low.z <= middle.z + size.z * 0.5 - margin \
		and high.x >= middle.x - size.x * 0.5 + margin \
		and high.x <= middle.x + size.x * 0.5 - margin \
		and high.z >= middle.z - size.z * 0.5 + margin \
		and high.z <= middle.z + size.z * 0.5 - margin,
		"ground_rect() contiene ambos extremos con margen")
func _check_move() -> void:
	print("[56] Streaming funcional al mover al jugador")
	if _player == null:
		_check.call(false, "hay un jugador en el grupo player para mover")
		return
	_home_pos = _player.global_position
	_home_center = _stream.center_chunk()
	_player.global_position = FAR_POS
	_stop_player()
	# La cámara de persecución suaviza el salto: hay que esperar a que llegue.
	await _wait_camera(FAR_POS)
	var moved: bool = await _wait_stream("el movimiento al centro lejano")
	var far_center: Vector2i = _stream.center_chunk()
	_far_loaded.clear()
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if bool(_stream.has_chunk(col, row)):
				_far_loaded.append(Vector2i(col, row))
	_check.call(moved and far_center != _home_center,
		"el centro cambia al moverse (%s → %s)" % [_home_center, far_center])
	_check.call(bool(_stream.has_chunk(far_center.x, far_center.y)),
		"la manzana %s del nuevo centro queda cargada" % far_center)
	_player.global_position = _home_pos
	_stop_player()
	var back: bool = await _wait_stream("la vuelta al centro original", _home_center)
	var home_center: Vector2i = _stream.center_chunk()
	var home_count: int = _stream.loaded_chunk_count()
	var unloaded := 0
	for key in _far_loaded:
		if not bool(_stream.has_chunk(key.x, key.y)):
			unloaded += 1
	_check.call(back and home_center == _home_center,
		"al volver, el centro recupera %s" % _home_center)
	_check.call(unloaded > 0, "se descargan %d manzanas que ya no están en radio" % unloaded)

func _stop_player() -> void:
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = Vector3.ZERO

## La cámara de persecución suaviza el teletransporte: espera a que se acerque
## al jugador antes de dar por buena su manzana.
func _wait_camera(target: Vector3) -> void:
	var camera := _tree.root.get_viewport().get_camera_3d()
	var started := Time.get_ticks_msec()
	while camera != null and Time.get_ticks_msec() - started < WAIT_MS:
		if camera.global_position.distance_to(target) <= 8.0:
			return
		await _tree.process_frame
## Tras el viaje no deben quedar manzanas cargadas más allá del radio con
## histéresis; solo las anclan actores dentro del alcance del anillo lejano.
func _check_hysteresis() -> void:
	print("[57] El streaming no acumula manzanas tras volver")
	var keep := CityConfig.DETAIL_RADIUS + CityConfig.DETAIL_KEEP
	var stale := 0
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if bool(_stream.has_chunk(col, row)) and _key_distance(Vector2i(col, row), _start_center) > keep:
				stale += 1
	_check.call(stale <= 20, "%d manzanas fuera del radio %.1f (tope 20)" % [stale, keep])
	_check.call(_stream.center_chunk() == _start_center,
		"el centro vuelve a %s sin deriva" % _start_center)

func _check_road_graph() -> void:
	print("[58] RoadGraph cubre toda la ciudad")
	var route := RoadGraph.route(Vector3(-475.0, 0.5, -500.0), Vector3(475.0, 0.5, 450.0))
	_check.call(route.size() >= 10,
		"la ruta devuelve %d puntos (mínimo 10)" % route.size())
	var on_street := not route.is_empty()
	for point in route:
		on_street = on_street and CityConfig.on_street(point, 0.6)
	_check.call(on_street, "los %d puntos caen sobre calles de la ciudad" % route.size())
func _check_no_gaps() -> void:
	print("[59] Sin huecos dentro del radio de detalle")
	var center: Vector2i = _stream.center_chunk()
	var reach := int(ceil(CityConfig.DETAIL_RADIUS))
	var total := 0
	var missing := 0
	for col in range(center.x - reach, center.x + reach + 1):
		for row in range(center.y - reach, center.y + reach + 1):
			if not CityConfig.in_bounds(col, row) or CityConfig.is_core(col, row) or CityConfig.is_harbor(col, row):
				continue
			if _key_distance(Vector2i(col, row), center) > CityConfig.DETAIL_RADIUS:
				continue
			total += 1
			if not bool(_stream.has_chunk(col, row)):
				missing += 1
	_check.call(total > 0 and missing == 0,
		"%d manzanas no-núcleo del radio cargadas (%d huecos)" % [total, missing])
