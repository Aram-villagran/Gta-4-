extends RefCounted
## Recuento del solver y cuellos de botella de perf_bench.gd.
## Sin class_name: perf_bench.gd lo importa mediante preload().

const PedKinematics := preload("res://scripts/pedestrian/ped_kinematics.gd")
const SLOW_FRAME_MS := 1000.0 / 75.0
## Posiciones XZ fijas del jugador: su arranque y a 300 m, fuera del núcleo.
const PLAYER_XZ := {"cerca": Vector2(-1.0, -9.0), "lejos": Vector2(300.0, 40.0)}


## Ancla al jugador en XZ cada tick: sin esto algo lo arrastra cientos de metros
## en un momento distinto en cada ejecución y las cifras no se pueden comparar.
static func pin_player(district: Node, place: String) -> void:
	var player := district.get_node("Player") as CharacterBody3D
	var xz: Vector2 = PLAYER_XZ[place]
	player.global_position = Vector3(xz.x, player.global_position.y, xz.y)
	player.velocity = Vector3.ZERO


## Lo instanciado frente a lo que integra el solver ahora mismo: vehículos y
## cuerpos rígidos sin freeze, ruedas de un VehicleBody3D no congelado y
## CharacterBody3D con _physics_process activo. StaticBody3D va aparte.
## rigid_* reparte cada RigidBody3D (vehículos incluidos) en despierto,
## dormido o congelado.
## peds_full: media por tick de peatones que ejecutaron move_and_slide().
static func solver_stats(node: Node, ticks: int) -> Dictionary:
	var s := {"veh": 0, "veh_on": 0, "wheels": 0, "wheels_on": 0, "bodies": 0,
		"bodies_on": 0, "static": 0, "rigid": 0,
		"rigid_awake": 0, "rigid_sleeping": 0, "rigid_frozen": 0}
	_walk(node, s)
	s["peds_full"] = float(PedKinematics.full_count) / maxi(ticks, 1)
	assert(s["rigid"] == s["rigid_awake"] + s["rigid_sleeping"] + s["rigid_frozen"])
	return s


static func _walk(node: Node, s: Dictionary) -> void:
	if node is VehicleBody3D:
		s["veh"] += 1
		s["veh_on"] += 0 if node.freeze else 1
	elif node is VehicleWheel3D:
		s["wheels"] += 1
		var body := node.get_parent() as VehicleBody3D
		s["wheels_on"] += 1 if body != null and not body.freeze else 0
	if node is RigidBody3D:
		_count_rigid(node, s)
	if node is RigidBody3D or node is CharacterBody3D:
		var on: bool = not node.freeze if node is RigidBody3D else node.is_physics_processing()
		s["bodies"] += 1
		s["bodies_on"] += 1 if on else 0
	elif node is StaticBody3D:
		s["static"] += 1
	for child in node.get_children():
		_walk(child, s)


static func _count_rigid(body: RigidBody3D, s: Dictionary) -> void:
	s["rigid"] += 1
	if body.freeze:
		s["rigid_frozen"] += 1
	elif body.sleeping:
		s["rigid_sleeping"] += 1
	else:
		s["rigid_awake"] += 1


## Frames por encima de 13.33 ms y cuántos tuvieron algún tick de física. El delta de
## _process mide la iteración anterior, así que se miran los ticks de esa iteración.
## tick_counts: Engine.get_physics_frames() en cada _process, calentamiento incluido.
static func slow_frames(frame_ms: PackedFloat64Array, tick_counts: PackedInt64Array) -> Dictionary:
	var slow := 0
	var with_tick := 0
	var offset := tick_counts.size() - frame_ms.size()
	for i in frame_ms.size():
		if frame_ms[i] <= SLOW_FRAME_MS:
			continue
		slow += 1
		var k := offset + i
		if k >= 2 and tick_counts[k - 1] > tick_counts[k - 2]:
			with_tick += 1
	return {"slow_frames_75fps": slow, "slow_frames_with_tick": with_tick}


## m: métricas de perf_bench (_metrics) más "meshes" del distrito.
static func bottlenecks(tree: SceneTree, s: Dictionary, m: Dictionary) -> void:
	var traffic := tree.get_nodes_in_group("traffic").size()
	var peds := tree.get_nodes_in_group("pedestrians").size()
	var rows: Array[Dictionary] = [
		{"name": "Física de tráfico y peatones", "ms": m["phys_p95"],
			"detail": "%d vehículos (%d activos), %d peatones, %d/%d ruedas activas, %d cuerpos activos" % [
				s["veh"], s["veh_on"], peds, s["wheels_on"], s["wheels"], s["bodies_on"]]},
		{"name": "Proceso/IA de tráfico y peatones", "ms": m["proc_p95"],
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
		m["frame_p95"], m["draws"], m["primitives"], m["meshes"]])
	if m["render_measured"]:
		print("     render CPU p95 %.2f ms | GPU p95 %.2f ms" % [
			m["render_cpu_p95"], m["render_gpu_p95"]])
	print("     frames > %.2f ms: %d (%d con tick de física, %d sin tick)" % [
		SLOW_FRAME_MS, m["slow_frames_75fps"], m["slow_frames_with_tick"],
		m["slow_frames_75fps"] - m["slow_frames_with_tick"]])
	print("nota: Proceso/IA usa el monitor de ~1 Hz y puede incluir picos.")
	if not m["render_measured"]:
		print("      render no se aísla en ms con el driver %s." % DisplayServer.get_name())


## Línea JSON que consume ci.yml. extra: preset, presupuestos y veredicto.
static func to_json(s: Dictionary, m: Dictionary, extra: Dictionary) -> String:
	var data := {
		"physics_mean_ms": snappedf(m["phys_mean"], 0.01),
		"physics_p95_ms": snappedf(m["phys_p95"], 0.01),
		"physics_tick_p50_ms": snappedf(m["tick_p50"], 0.01),
		"physics_tick_p95_ms": snappedf(m["tick_p95"], 0.01),
		"physics_tick_max_ms": snappedf(m["tick_max"], 0.01),
		"frame_p95_ms": snappedf(m["frame_p95"], 0.01),
		"slow_frames_75fps": m["slow_frames_75fps"],
		"slow_frames_with_tick": m["slow_frames_with_tick"],
		"low_processor": OS.low_processor_usage_mode,
		"bodies_total": s["rigid"],
		"bodies_active_awake": s["rigid_awake"],
		"bodies_sleeping": s["rigid_sleeping"],
		"bodies_frozen": s["rigid_frozen"],
		"peds_move_and_slide_mean": snappedf(s["peds_full"], 0.1),
		"display_driver": DisplayServer.get_name(),
		"render_time_headless": DisplayServer.get_name() == "headless",
		"render_time_measured": m["render_measured"],
		"render_cpu_mean_ms": snappedf(m["render_cpu_mean"], 0.01),
		"render_cpu_p95_ms": snappedf(m["render_cpu_p95"], 0.01),
		"render_gpu_mean_ms": snappedf(m["render_gpu_mean"], 0.01),
		"render_gpu_p95_ms": snappedf(m["render_gpu_p95"], 0.01),
	}
	data.merge(extra)
	return JSON.stringify(data)


## Contadores a cero al empezar el muestreo. AiScheduler va por ruta, como abajo.
static func reset_counters(ai_scheduler: String) -> void:
	PedKinematics.reset_counters()
	if ResourceLoader.exists(ai_scheduler):
		load(ai_scheduler).call(&"reset_counters")


static func count_class(node: Node, type_name: String) -> int:
	var total := 1 if node.is_class(type_name) else 0
	for child in node.get_children():
		total += count_class(child, type_name)
	return total


## Contadores de AiScheduler. Se carga por ruta para compilar también sin él.
static func print_ai_scheduler(path: String) -> void:
	var script: Script = load(path) if FileAccess.file_exists(path) else null
	if script == null:
		return
	var parts := PackedStringArray()
	var stats: Dictionary = script.call(&"stats")
	for key in ["ticks_near", "ticks_far_run", "ticks_far_skipped"]:
		parts.append("%s %d" % [key, int(stats.get(key, 0))])
	if not parts.is_empty():
		print("AiScheduler: %s" % " | ".join(parts))
