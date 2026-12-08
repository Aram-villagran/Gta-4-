extends SceneTree
## Banco de rendimiento de la escena principal (Fase 5B).
## Mide 240 fotogramas tras un calentamiento y evalúa 60/75/90 FPS.
## Uso:
##   godot --headless --path . -s res://tools/perf_bench.gd -- --frames=240
##   godot --path . -s res://tools/perf_bench.gd -- --frames=240 --warmup=30
## Argumentos de usuario: --frames=N, --warmup=N, --grid=N, --queries=N.

const SpatialGridScript := preload("res://scripts/core/spatial_grid.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")

const DISTRICT := "res://scenes/world/district_01.tscn"
const DEFAULT_FRAMES := 240
## Los monitores de CPU se refrescan a ~1 Hz: el calentamiento va en segundos.
const DEFAULT_WARMUP := 2.0
const DEFAULT_GRID := 4000
const DEFAULT_QUERIES := 1000
const GRID_HALF := 1000.0
const TARGET_FPS: Array[float] = [60.0, 75.0, 90.0]

var _district: Node = null
var _headless := false
var _frames_target := DEFAULT_FRAMES
var _warmup := DEFAULT_WARMUP
var _warm_time := 0.0
var _grid_items := DEFAULT_GRID
var _queries := DEFAULT_QUERIES
var _frame_ms := PackedFloat64Array()
var _process_ms := PackedFloat64Array()
var _physics_ms := PackedFloat64Array()
var _draws := PackedFloat64Array()
var _primitives := PackedFloat64Array()
var _grid_total_us := 0
var _grid_max_us := 0
var _grid_results := 0
var _grid = null


func _initialize() -> void:
	_headless = DisplayServer.get_name() == "headless"
	if not _headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			_frames_target = maxi(int(arg.trim_prefix("--frames=")), 1)
		elif arg.begins_with("--warmup="):
			_warmup = maxf(float(arg.trim_prefix("--warmup=")), 0.0)
		elif arg.begins_with("--grid="):
			_grid_items = maxi(int(arg.trim_prefix("--grid=")), 1)
		elif arg.begins_with("--queries="):
			_queries = maxi(int(arg.trim_prefix("--queries=")), 1)
	print("== LIBERTY · perf_bench Fase 5B ==")
	print("modo: %s | CPU: %s | GPU: %s" % [
		"headless" if _headless else "visual", OS.get_processor_name(),
		RenderingServer.get_video_adapter_name()])
	print("objetivo: %d fotogramas, calentamiento %.1f s, grid %d ids, %d consultas" % [
		_frames_target, _warmup, _grid_items, _queries])


func _process(delta: float) -> bool:
	if _district == null:
		_load_district()
		return _district == null
	_warm_time += delta
	if _warm_time < _warmup:
		return false
	_frame_ms.append(delta * 1000.0)
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_primitives.append(
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if _frame_ms.size() >= _frames_target:
		_bench_grid()
		_report()
		quit(0)
		return true
	return false


func _load_district() -> void:
	var packed: PackedScene = load(DISTRICT)
	if packed == null:
		print("ERROR: no se pudo cargar %s" % DISTRICT)
		return
	_district = packed.instantiate()
	root.add_child(_district)


## Mil consultas con posiciones y radios deterministas sobre 4.000 ids.
func _bench_grid() -> void:
	_grid = SpatialGridScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	var tags: Array[StringName] = [&"traffic", &"pedestrian", &"prop"]
	for i in _grid_items:
		var pos := Vector3(rng.randf_range(-GRID_HALF, GRID_HALF), 0.0,
			rng.randf_range(-GRID_HALF, GRID_HALF))
		_grid.register(i, pos, tags[i % tags.size()])
	var centers: Array[Vector3] = []
	var radii: Array[float] = []
	for i in _queries:
		centers.append(Vector3(rng.randf_range(-GRID_HALF, GRID_HALF), 0.0,
			rng.randf_range(-GRID_HALF, GRID_HALF)))
		radii.append(rng.randf_range(20.0, 200.0))
	for i in 100:
		_grid.query_radius(centers[i % _queries], radii[i % _queries], &"")
	_grid_total_us = 0
	_grid_max_us = 0
	_grid_results = 0
	for i in _queries:
		var filter: StringName = &"" if i % 2 == 0 else &"traffic"
		var started := Time.get_ticks_usec()
		var found: Array = _grid.query_radius(centers[i], radii[i], filter)
		var elapsed := Time.get_ticks_usec() - started
		_grid_total_us += elapsed
		_grid_max_us = maxi(_grid_max_us, elapsed)
		_grid_results += found.size()


func _report() -> void:
	var frame_mean := _avg(_frame_ms)
	var frame_p95 := _pct(_frame_ms, 0.95)
	var proc_mean := _avg(_process_ms)
	var proc_p95 := _pct(_process_ms, 0.95)
	var phys_mean := _avg(_physics_ms)
	var phys_p95 := _pct(_physics_ms, 0.95)
	var draws := _avg(_draws)
	var primitives := _avg(_primitives)
	print("")
	print("== línea base real (%d fotogramas) ==" % _frame_ms.size())
	print("frame total : media %.2f ms (%.1f fps) | p95 %.2f ms (%.1f fps)" % [
		frame_mean, _fps(frame_mean), frame_p95, _fps(frame_p95)])
	print("CPU process : media %.2f ms | p95 %.2f ms (monitor ~1 Hz)" % [
		proc_mean, proc_p95])
	print("CPU physics : media %.2f ms | p95 %.2f ms" % [phys_mean, phys_p95])
	print("draw calls  : %.0f/frame | primitivas: %.0f/frame" % [draws, primitives])
	print("SpatialGrid : %d consultas en %.2f ms | media %.2f µs | máx %d µs | %.1f resultados/consulta" % [
		_queries, float(_grid_total_us) / 1000.0,
		float(_grid_total_us) / float(_queries), _grid_max_us,
		float(_grid_results) / float(_queries)])
	print("")
	print("== margen por objetivo (criterio: p95 del frame) ==")
	for target in TARGET_FPS:
		var budget := 1000.0 / target
		var verdict := "CUMPLE" if frame_p95 <= budget else "NO CUMPLE"
		print("%s %3.0f FPS (%5.2f ms): p95 %5.2f ms → margen %+6.2f ms | media %5.2f ms → margen %+6.2f ms" % [
			verdict, target, budget, frame_p95, budget - frame_p95,
			frame_mean, budget - frame_mean])
	if _headless:
		print("nota: en headless no hay render real; draw calls/primitivas pueden ser 0.")
	print("nota: los monitores TIME_PROCESS/TIME_PHYSICS_PROCESS se refrescan a ~1 Hz;")
	print("      el frame total es por fotograma y manda para los objetivos de FPS.")
	_audit()
	_bottlenecks(frame_p95, proc_p95, phys_p95, draws, primitives)


func _audit() -> void:
	var traffic := get_nodes_in_group("traffic").size()
	var peds := get_nodes_in_group("pedestrians").size()
	var mix := {}
	for vehicle in get_nodes_in_group("traffic"):
		var key := String(vehicle.get("vehicle_class"))
		mix[key] = int(mix.get(key, 0)) + 1
	var hoods := PackedStringArray()
	for hood in CityConfig.NEIGHBORHOODS:
		hoods.append(String(hood))
	print("")
	print("== auditoría de la escena principal ==")
	print("vehículos: %d | clases: %s" % [traffic, str(mix)])
	print("peatones: %d | barrios: %s" % [peds, ", ".join(hoods)])
	print("mallas: %d | ruedas: %d | cuerpos físicos: %d" % [
		_count_class(_district, "MeshInstance3D") \
			+ _count_class(_district, "MultiMeshInstance3D"),
		_count_class(_district, "VehicleWheel3D"),
		_count_class(_district, "RigidBody3D") \
			+ _count_class(_district, "CharacterBody3D")])


func _bottlenecks(frame_p95: float, proc_p95: float, phys_p95: float,
		draws: float, primitives: float) -> void:
	var traffic := get_nodes_in_group("traffic").size()
	var peds := get_nodes_in_group("pedestrians").size()
	var wheels := _count_class(_district, "VehicleWheel3D")
	var bodies := _count_class(_district, "RigidBody3D") \
		+ _count_class(_district, "CharacterBody3D")
	var meshes := _count_class(_district, "MeshInstance3D") \
		+ _count_class(_district, "MultiMeshInstance3D")
	var rows: Array[Dictionary] = [
		{"name": "Física de tráfico y peatones", "ms": phys_p95,
			"detail": "%d vehículos, %d peatones, %d ruedas, %d cuerpos" % [
				traffic, peds, wheels, bodies]},
		{"name": "Proceso/IA de tráfico y peatones", "ms": proc_p95,
			"detail": "%d vehículos y %d peatones con scripts" % [traffic, peds]},
	]
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["ms"]) > float(b["ms"]))
	print("")
	print("== 3 principales cuellos de botella (p95) ==")
	for i in rows.size():
		var row: Dictionary = rows[i]
		print("  %d. %s: %.2f ms — %s" % [i + 1, row["name"], row["ms"], row["detail"]])
	print("  3. Render de ciudad: frame p95 %.2f ms — %.0f draw calls, %.0f primitivas, %d mallas" % [
		frame_p95, draws, primitives, meshes])
	print("nota: Proceso/IA usa el monitor de ~1 Hz y puede incluir picos;")
	print("      render no se aísla en ms con los monitores actuales.")


func _avg(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _pct(values: PackedFloat64Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var index := clampi(int(ceil(float(sorted.size()) * p)) - 1, 0,
		sorted.size() - 1)
	return sorted[index]


func _fps(ms: float) -> float:
	return 1000.0 / ms if ms > 0.0 else 0.0


func _count_class(node: Node, type_name: String) -> int:
	var total := 1 if node.is_class(type_name) else 0
	for child in node.get_children():
		total += _count_class(child, type_name)
	return total
