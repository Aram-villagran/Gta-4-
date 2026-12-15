extends SceneTree
## Banco de rendimiento de la escena principal (Fase 5B).
## Mide 240 fotogramas tras un calentamiento y evalúa 60/75/90 FPS. Al final
## informa del escalado 3D, RenderOptimizer y mallas vivas. Uso:
##   godot --headless --path . -s res://tools/perf_bench.gd -- --frames=240
##   godot --path . -s res://tools/perf_bench.gd -- --frames=240 --warmup=30
## Argumentos de usuario: --frames=N, --warmup=N, --grid=N, --queries=N, --json.
const SpatialGridScript := preload("res://scripts/core/spatial_grid.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const DISTRICT := "res://scenes/world/district_01.tscn"
const AI_SCHEDULER := "res://scripts/core/ai_scheduler.gd"
const RENDER_OPTIMIZER := "res://scripts/world/render_optimizer.gd"
const SCALING := {0: "Bilinear", 1: "FSR 1.0", 2: "FSR 2.2", 5: "Nearest"}
const DEFAULT_FRAMES := 240
## Los monitores de CPU se refrescan a ~1 Hz: el calentamiento va en segundos.
const DEFAULT_WARMUP := 2.0
const DEFAULT_GRID := 4000
const DEFAULT_QUERIES := 1000
const GRID_HALF := 1000.0
const TARGET_FPS: Array[float] = [60.0, 75.0, 90.0]
const BUDGET_PHYSICS_P95_MS := 7.80
const BUDGET_FRAME_P95_MS := 11.11
var _district: Node = null
var _headless := false
var _json_mode := false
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
## Instantánea del solver tomada una vez al final del muestreo.
var _solver := {}
func _initialize() -> void:
	_headless = DisplayServer.get_name() == "headless"
	if not _headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg == "--json":
			_json_mode = true
		elif arg.begins_with("--frames="):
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
	if _frame_ms.is_empty() and ResourceLoader.exists(AI_SCHEDULER): load(AI_SCHEDULER).call(&"reset_counters")
	_frame_ms.append(delta * 1000.0)
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_primitives.append(
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if _frame_ms.size() >= _frames_target:
		_bench_grid()
		_finish()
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
	var proc_p95 := _pct(_process_ms, 0.95)
	var phys_p95 := _pct(_physics_ms, 0.95)
	var draws := _avg(_draws)
	var primitives := _avg(_primitives)
	print("\n== línea base real (%d fotogramas) ==" % _frame_ms.size())
	print("frame total : media %.2f ms (%.1f fps) | p95 %.2f ms (%.1f fps)" % [
		frame_mean, _fps(frame_mean), frame_p95, _fps(frame_p95)])
	print("CPU process : media %.2f ms | p95 %.2f ms (monitor ~1 Hz)" % [
		_avg(_process_ms), proc_p95])
	print("CPU physics : media %.2f ms | p95 %.2f ms" % [_avg(_physics_ms), phys_p95])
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
		print("nota: en headless no hay render real, draw calls/primitivas pueden ser 0.")
	print("nota: los monitores TIME_PROCESS/TIME_PHYSICS_PROCESS se refrescan a ~1 Hz.")
	print("      el frame total es por fotograma y manda para los objetivos de FPS.")
	_solver = _solver_stats(_district, {"veh": 0, "veh_on": 0, "wheels": 0,
		"wheels_on": 0, "bodies": 0, "bodies_on": 0, "static": 0, "peds_full": 0})
	_audit()
	_bottlenecks(frame_p95, proc_p95, phys_p95, draws, primitives)
	_print_render()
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
	var s := _solver
	print("")
	print("== auditoría de la escena principal ==")
	print("vehículos: %d | clases: %s" % [traffic, str(mix)])
	print("peatones: %d (física completa %d) | barrios: %s" % [
		peds, s["peds_full"], ", ".join(hoods)])
	print("mallas: %d | ruedas: %d | cuerpos físicos: %d" % [
		_count_class(_district, "MeshInstance3D") \
			+ _count_class(_district, "MultiMeshInstance3D"), s["wheels"], s["bodies"]])
	print("solver (al final del muestreo): vehículos: %d (activos %d, congelados %d) | ruedas: %d (activas %d) | cuerpos: %d (activos %d, estáticos %d)" % [
		s["veh"], s["veh_on"], s["veh"] - s["veh_on"], s["wheels"], s["wheels_on"],
		s["bodies"], s["bodies_on"], s["static"]])
	_print_ai_scheduler()
## Contadores de AiScheduler. Se carga por ruta para compilar también sin él.
func _print_ai_scheduler() -> void:
	var script: Script = load(AI_SCHEDULER) if FileAccess.file_exists(AI_SCHEDULER) else null
	if script == null:
		return
	var parts := PackedStringArray()
	var stats: Dictionary = script.call(&"stats")
	for key in ["ticks_near", "ticks_far_run", "ticks_far_skipped"]:
		parts.append("%s %d" % [key, int(stats.get(key, 0))])
	if not parts.is_empty():
		print("AiScheduler: %s" % " | ".join(parts))
## Escalado 3D activo, contadores de RenderOptimizer (por ruta: compila sin él,
## contrato `static func stats() -> Dictionary`) y mallas vivas al final.
func _print_render() -> void:
	var vp := root as Viewport
	print("\n== render ==")
	print("escalado 3D: %s (modo %d) | scale %.2f | MSAA 3D %d | AA pantalla %d | TAA %s" % [
		SCALING.get(vp.scaling_3d_mode, "?"), vp.scaling_3d_mode, vp.scaling_3d_scale,
		vp.msaa_3d, vp.screen_space_aa, vp.use_taa])
	var meshes := _count_class(root, "MeshInstance3D")
	var script: Script = load(RENDER_OPTIMIZER) if ResourceLoader.exists(RENDER_OPTIMIZER) else null
	var has_stats := script != null and script.get_script_method_list().any(
		func(m: Dictionary) -> bool: return m["name"] == "stats")
	if not has_stats:
		print("render_optimizer: no instalado")
	else:
		var st: Dictionary = script.call("stats")
		var removed := int(st.get("meshes_removed", 0))
		print("render_optimizer: %d MultiMeshInstance3D creados (%d mallas agrupadas) | MeshInstance3D individuales -%d (%.1f%%) | sombras off %d | rango %d | raíces %d" % [
			int(st.get("batches_created", 0)), int(st.get("meshes_batched", 0)), removed,
			100.0 * removed / maxf(float(removed + meshes), 1.0),
			int(st.get("shadows_disabled", 0)), int(st.get("ranged", 0)),
			int(st.get("roots", 0))])
	print("vivos al final: MeshInstance3D %d | MultiMeshInstance3D %d" % [
		meshes, _count_class(root, "MultiMeshInstance3D")])
## Lo instanciado frente a lo que integra el solver ahora mismo: vehículos y
## cuerpos rígidos sin freeze, ruedas de un VehicleBody3D no congelado y
## CharacterBody3D con _physics_process activo. StaticBody3D va aparte.
func _solver_stats(node: Node, s: Dictionary) -> Dictionary:
	if node is VehicleBody3D:
		s["veh"] += 1
		s["veh_on"] += 0 if node.freeze else 1
	elif node is VehicleWheel3D:
		s["wheels"] += 1
		var body := node.get_parent() as VehicleBody3D
		s["wheels_on"] += 1 if body != null and not body.freeze else 0
	if node is RigidBody3D or node is CharacterBody3D:
		var on: bool = not node.freeze if node is RigidBody3D else node.is_physics_processing()
		s["bodies"] += 1
		s["bodies_on"] += 1 if on else 0
		s["peds_full"] += 1 if on and node is CharacterBody3D \
			and node.is_in_group("pedestrians") else 0
	elif node is StaticBody3D:
		s["static"] += 1
	for child in node.get_children():
		_solver_stats(child, s)
	return s
func _bottlenecks(frame_p95: float, proc_p95: float, phys_p95: float,
		draws: float, primitives: float) -> void:
	var traffic := get_nodes_in_group("traffic").size()
	var peds := get_nodes_in_group("pedestrians").size()
	var s := _solver
	var meshes := _count_class(_district, "MeshInstance3D") \
		+ _count_class(_district, "MultiMeshInstance3D")
	var rows: Array[Dictionary] = [
		{"name": "Física de tráfico y peatones", "ms": phys_p95,
			"detail": "%d vehículos (%d activos), %d peatones, %d/%d ruedas activas, %d cuerpos activos" % [
				s["veh"], s["veh_on"], peds, s["wheels_on"], s["wheels"], s["bodies_on"]]},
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
	print("nota: Proceso/IA usa el monitor de ~1 Hz y puede incluir picos.")
	print("      render no se aísla en ms con los monitores actuales.")
func _avg(values: PackedFloat64Array) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / float(maxi(values.size(), 1))

func _pct(values: PackedFloat64Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(ceil(float(sorted.size()) * p)) - 1, 0, sorted.size() - 1)]


func _fps(ms: float) -> float:
	return 1000.0 / ms if ms > 0.0 else 0.0


func _count_class(node: Node, type_name: String) -> int:
	var total := 1 if node.is_class(type_name) else 0
	for child in node.get_children():
		total += _count_class(child, type_name)
	return total


## Cierre del banco: informe legible, JSON opcional y puerta de presupuesto.
## Sale con código 1 si la física p95 o el frame p95 superan su presupuesto.
func _finish() -> void:
	_report()
	var phys_mean := _avg(_physics_ms)
	var phys_p95 := _pct(_physics_ms, 0.95)
	var frame_p95 := _pct(_frame_ms, 0.95)
	var passed: bool = phys_p95 <= BUDGET_PHYSICS_P95_MS and frame_p95 <= BUDGET_FRAME_P95_MS
	if _json_mode:
		print(JSON.stringify({
			"physics_mean_ms": snappedf(phys_mean, 0.01),
			"physics_p95_ms": snappedf(phys_p95, 0.01),
			"frame_p95_ms": snappedf(frame_p95, 0.01),
			"budget_physics_p95_ms": BUDGET_PHYSICS_P95_MS,
			"budget_frame_p95_ms": BUDGET_FRAME_P95_MS,
			"passed": passed,
		}))
	quit(0 if passed else 1)
