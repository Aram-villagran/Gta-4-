extends SceneTree
## Banco de rendimiento de la escena principal (Fase 5B).
## Mide 240 fotogramas tras un calentamiento y evalúa 60/75/90 FPS. Al final
## informa del escalado 3D, RenderOptimizer y mallas vivas. Uso:
##   godot --headless --path . -s res://tools/perf_bench.gd -- --frames=240
##   godot --path . -s res://tools/perf_bench.gd -- --frames=240 --warmup=30
## Argumentos de usuario: --frames=N, --warmup=N, --grid=N, --queries=N, --json,
## --preset=baja|media|alta (sin él manda la escena, como en CI),
## --player=cerca|lejos (fijo en el arranque o a 300 m, cerca por defecto).
const SpatialGridScript := preload("res://scripts/core/spatial_grid.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const PerfBenchReport := preload("res://tools/perf_bench_report.gd")
const Presets := preload("res://scripts/core/graphics_presets.gd")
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
var _tick_ms := PackedFloat64Array()
var _tick_start := 0
var _tick_counts := PackedInt64Array()
var _preset := ""
var _player := "cerca"
var _draws := PackedFloat64Array()
var _primitives := PackedFloat64Array()
var _render_cpu_ms := PackedFloat64Array()
var _render_gpu_ms := PackedFloat64Array()
var _viewport_rid := RID()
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
	_viewport_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport_rid, true)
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
		elif arg.begins_with("--preset="):
			_preset = arg.trim_prefix("--preset=")
		elif arg.begins_with("--player="):
			_player = arg.trim_prefix("--player=")
	print("== LIBERTY · perf_bench Fase 5B ==")
	print("modo: %s | CPU: %s | GPU: %s" % [
		"headless" if _headless else "visual", OS.get_processor_name(),
		RenderingServer.get_video_adapter_name()])
	print("objetivo: %d fotogramas, calentamiento %.1f s, grid %d ids, %d consultas" % [
		_frames_target, _warmup, _grid_items, _queries])
	print("low_processor_usage_mode: %s (solo se informa, no se altera)" % OS.low_processor_usage_mode)
	print("preset: %s | jugador: %s" % [_preset if _preset != "" else "el de la escena", _player])
## Un tick va desde aquí hasta el siguiente tick o el _process del frame: incluye
## scripts, navegación y solver; no el sync previo del servidor de física.
func _physics_process(_delta: float) -> bool:
	_close_tick()
	if _district != null: PerfBenchReport.pin_player(_district, _player)
	if not _frame_ms.is_empty():
		_tick_start = Time.get_ticks_usec()
	return false
func _close_tick() -> void:
	if _tick_start > 0:
		_tick_ms.append(float(Time.get_ticks_usec() - _tick_start) / 1000.0)
		_tick_start = 0
func _process(delta: float) -> bool:
	_close_tick()
	if _district == null:
		_load_district()
		return _district == null
	_warm_time += delta
	_tick_counts.append(Engine.get_physics_frames())
	if _warm_time < _warmup:
		return false
	if _frame_ms.is_empty(): PerfBenchReport.reset_counters(AI_SCHEDULER)
	_frame_ms.append(delta * 1000.0)
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_primitives.append(
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_render_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(_viewport_rid))
	_render_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid))
	if _frame_ms.size() >= _frames_target:
		_bench_grid()
		_finish()
		return true
	return false
func _load_district() -> void:
	if _preset != "" and not Presets.PRESETS.has(_preset):
		print("ERROR: preset desconocido '%s', usa %s" % [_preset, ", ".join(Presets.IDS)])
		quit(1)
		return
	if not PerfBenchReport.PLAYER_XZ.has(_player):
		print("ERROR: jugador desconocido '%s', usa cerca o lejos" % _player)
		quit(1)
		return
	var packed: PackedScene = load(DISTRICT)
	if packed == null:
		print("ERROR: no se pudo cargar %s" % DISTRICT)
		return
	_district = packed.instantiate()
	root.add_child(_district)
	if _preset != "":
		Presets.apply(self, root, _preset)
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
	print("tick física : p50 %.2f ms | p95 %.2f ms | máx %.2f ms (%d ticks reales)" % [
		_pct(_tick_ms, 0.50), _pct(_tick_ms, 0.95), _pct(_tick_ms, 1.0), _tick_ms.size()])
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
	print("peatones: %d (move_and_slide por tick %.1f) | barrios: %s" % [
		peds, s["peds_full"], ", ".join(hoods)])
	print("mallas: %d | ruedas: %d | cuerpos físicos: %d" % [
		PerfBenchReport.count_class(_district, "MeshInstance3D") \
			+ PerfBenchReport.count_class(_district, "MultiMeshInstance3D"), s["wheels"], s["bodies"]])
	print("solver (al final del muestreo): vehículos: %d (activos %d, congelados %d) | ruedas: %d (activas %d) | cuerpos: %d (activos %d, estáticos %d)" % [
		s["veh"], s["veh_on"], s["veh"] - s["veh_on"], s["wheels"], s["wheels_on"],
		s["bodies"], s["bodies_on"], s["static"]])
	print("cuerpos rígidos: %d (despiertos %d, dormidos %d, congelados %d)" % [
		s["rigid"], s["rigid_awake"], s["rigid_sleeping"], s["rigid_frozen"]])
	PerfBenchReport.print_ai_scheduler(AI_SCHEDULER)
## Escalado 3D activo, contadores de RenderOptimizer (por ruta: compila sin él,
## contrato `static func stats() -> Dictionary`) y mallas vivas al final.
func _print_render(m: Dictionary) -> void:
	var vp := root as Viewport
	print("\n== render ==")
	print("escalado 3D: %s (modo %d) | scale %.2f | MSAA 3D %d | AA pantalla %d | TAA %s" % [
		SCALING.get(vp.scaling_3d_mode, "?"), vp.scaling_3d_mode, vp.scaling_3d_scale,
		vp.msaa_3d, vp.screen_space_aa, vp.use_taa])
	var meshes := PerfBenchReport.count_class(root, "MeshInstance3D")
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
		meshes, PerfBenchReport.count_class(root, "MultiMeshInstance3D")])
	if m["render_measured"]:
		print("tiempo de render: CPU media %.2f ms | p95 %.2f ms | GPU media %.2f ms | p95 %.2f ms" % [
			m["render_cpu_mean"], m["render_cpu_p95"], m["render_gpu_mean"], m["render_gpu_p95"]])
	else:
		print("tiempo de render: sin medición con el driver %s (valores 0)" % DisplayServer.get_name())
## p95/medias del muestreo; render_measured es false si el driver no mide (headless).
func _metrics() -> Dictionary:
	var m := {
		"frame_p95": _pct(_frame_ms, 0.95), "proc_p95": _pct(_process_ms, 0.95),
		"phys_p95": _pct(_physics_ms, 0.95), "phys_mean": _avg(_physics_ms),
		"tick_p50": _pct(_tick_ms, 0.50), "tick_p95": _pct(_tick_ms, 0.95),
		"tick_max": _pct(_tick_ms, 1.0),
		"draws": _avg(_draws), "primitives": _avg(_primitives),
		"render_cpu_mean": _avg(_render_cpu_ms), "render_cpu_p95": _pct(_render_cpu_ms, 0.95),
		"render_gpu_mean": _avg(_render_gpu_ms), "render_gpu_p95": _pct(_render_gpu_ms, 0.95),
		"meshes": PerfBenchReport.count_class(_district, "MeshInstance3D") \
			+ PerfBenchReport.count_class(_district, "MultiMeshInstance3D"),
	}
	m.merge(PerfBenchReport.slow_frames(_frame_ms, _tick_counts))
	m["render_measured"] = m["render_cpu_p95"] > 0.0 or m["render_gpu_p95"] > 0.0
	return m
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
## Cierre del banco: informe legible, JSON opcional y puerta de presupuesto.
## Sale con código 1 si la física p95 o el frame p95 superan su presupuesto.
func _finish() -> void:
	_report()
	var m := _metrics()
	_solver = PerfBenchReport.solver_stats(_district, _tick_ms.size())
	_audit()
	PerfBenchReport.bottlenecks(self, _solver, m)
	_print_render(m)
	var passed: bool = m["phys_p95"] <= BUDGET_PHYSICS_P95_MS \
		and m["frame_p95"] <= BUDGET_FRAME_P95_MS
	if _json_mode:
		print(PerfBenchReport.to_json(_solver, m, {
			"preset": _preset if _preset != "" else null,
			"player": _player,
			"budget_physics_p95_ms": BUDGET_PHYSICS_P95_MS,
			"budget_frame_p95_ms": BUDGET_FRAME_P95_MS,
			"passed": passed,
		}))
	quit(0 if passed else 1)
