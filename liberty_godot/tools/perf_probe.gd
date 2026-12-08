extends SceneTree
## Medición de 2.0: frame time, dibujos, memoria y física por escenario.
## Se ejecuta EN VENTANA (sin --headless) y no se toca ni se minimiza:
##   GODOT --path . -s res://tools/perf_probe.gd [-- --preset=alta] [-- --only=filtro]

const Presets := preload("res://scripts/core/graphics_presets.gd")
const DISTRICT := "res://scenes/world/district_01.tscn"
const BUILDER := "res://scripts/world/district_builder.gd"
const SEDAN := "res://scenes/vehicle/sedan.tscn"
const WALK_POINT := Vector3(0.0, 1.0, -25.0)
const CAR_START := Vector3(0.0, 1.0, 250.0)
const PLAYER_AWAY := Vector3(-150.0, 1.0, 45.0)
const STREET_EYE := Vector3(0.0, 2.0, 55.0)
const STREET_LOOK := Vector3(0.0, 1.0, -120.0)
const AERIAL_EYE := Vector3(0.0, 300.0, 430.0)
const WARMUP := 2.0
const SAMPLE := 8.0
const DAY_TIME := 120.0
const NIGHT_TIME := 340.0
const BLOCKS_PER_COPY := 12
const COPY_X := 200.0
const COPY_Z := 150.0
const STRESS_NAME := "manzanas"

var _steps: Array = []
var _step := 0
var _started := false
var _t := 0.0
var _take := false
var _frames: PackedFloat64Array = []
var _data: Array[Dictionary] = []
var _district: Node = null
var _car: VehicleBody3D = null
var _speed := 0.0
var _temp: Node3D = null
var _env: Environment = null
var _daynight: Node = null
var _physics_sum := 0.0
var _physics_count := 0
var _build_ms := 0.0
var _preset_id := ""


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_title("LIBERTY · probe 2.0 (no tocar)")
	Engine.max_fps = 0
	print("GPU: %s | CPU: %s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name()])
	print("física: %s | ventana: %s" % [ProjectSettings.get_setting("physics/3d/physics_engine"),
		DisplayServer.window_get_size()])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="):
			_preset_id = arg.trim_prefix("--preset=")
	print("preset: %s" % (_preset_id if _preset_id != "" else "el de la escena"))
	_steps = [
		["a pie de día", func() -> void: _setup_walk(DAY_TIME, true)],
		["a pie de noche", func() -> void: _setup_walk(NIGHT_TIME, true)],
		["noche sin niebla volumétrica", func() -> void: _setup_walk(NIGHT_TIME, false)],
		["sedán a 40 km/h", func() -> void: _setup_car(40.0)],
		["sedán a 80 km/h", func() -> void: _setup_car(80.0)],
		["sedán a 120 km/h", func() -> void: _setup_car(120.0)],
	]
	for blocks in [12, 24, 48, 108]:
		_steps.append(["%d manzanas vistas desde arriba" % blocks,
			func() -> void: _setup_stress(blocks, false)])
		_steps.append(["%d manzanas a pie de calle" % blocks,
			func() -> void: _setup_stress(blocks, true)])
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--only="):
			continue
		var filtro := arg.trim_prefix("--only=")
		_steps = _steps.filter(func(paso: Array) -> bool:
			return filtro in String(paso[0]))


func _process(delta: float) -> bool:
	if _steps.is_empty(): return true
	if not _started:
		_started = true
		_start_step()
		return false
	if _step >= _steps.size():
		return true
	_t += delta
	if _t >= WARMUP:
		_take = true
	if _take:
		_frames.append(delta * 1000.0)
		_physics_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		_physics_count += 1
	if _t >= WARMUP + SAMPLE:
		_close_step()
	return false


## El sedán mantiene recta y velocidad fija (medida de render, no de física).
func _physics_process(_delta: float) -> bool:
	if _car != null and is_instance_valid(_car):
		_car.global_rotation = Vector3.ZERO
		var velocity := _car.linear_velocity
		velocity.x = 0.0
		velocity.z = -_speed
		_car.linear_velocity = velocity
	return false


func _start_step() -> void:
	_t = 0.0
	_take = false
	_frames = PackedFloat64Array()
	_physics_sum = 0.0
	_physics_count = 0
	print("· %s" % _steps[_step][0])
	(_steps[_step][1] as Callable).call()
	if _preset_id != "":
		Presets.apply(self, root, _preset_id)


func _setup_walk(night_hour: float, fog: bool) -> void:
	_free_car()
	_load_district()
	_apply_time(night_hour)
	_env.volumetric_fog_enabled = fog
	var player: Node3D = _district.get_node("Player")
	player.global_position = WALK_POINT
	player.rotation = Vector3.ZERO
	(_district.get_node("CameraRig") as Node).set_target(player, false)


func _setup_car(kmh: float) -> void:
	_free_car()
	_load_district()
	_apply_time(DAY_TIME)
	_env.volumetric_fog_enabled = true
	(_district.get_node("Player") as Node3D).global_position = PLAYER_AWAY
	_car = load(SEDAN).instantiate()
	root.add_child(_car)
	_car.global_transform = Transform3D(Basis(), CAR_START)
	_speed = kmh / 3.6
	(_district.get_node("CameraRig") as Node).set_target(_car, false)


## Estrés: solo manzanas, sin peatones ni tráfico, en una escena temporal.
func _setup_stress(blocks: int, street: bool) -> void:
	_clear_scene()
	_apply_time(DAY_TIME)
	var daynight := _day_night()
	if daynight != null:
		daynight.set_process(false)
	_temp = Node3D.new()
	root.add_child(_temp)
	var world_env := WorldEnvironment.new(); world_env.environment = _env
	_temp.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, -35.0, 0.0)
	sun.light_energy = 1.2
	_temp.add_child(sun)
	var camera := Camera3D.new()
	_temp.add_child(camera)
	if street:
		camera.look_at_from_position(STREET_EYE, STREET_LOOK)
	else:
		camera.look_at_from_position(AERIAL_EYE, Vector3.ZERO)
	camera.current = true
	var builder_script: Script = load(BUILDER)
	var started := Time.get_ticks_usec()
	for i in int(blocks / BLOCKS_PER_COPY):
		var builder: Node3D = Node3D.new()
		builder.set_script(builder_script)
		builder.position = Vector3(float(i % 3) * COPY_X - COPY_X, 0.0,
			float(floori(i / 3.0)) * COPY_Z - COPY_Z)
		_temp.add_child(builder)
	_build_ms = float(Time.get_ticks_usec() - started) / 1000.0 / float(blocks)


func _load_district() -> void:
	if _district != null:
		return
	if _temp != null:
		_temp.free()
		_temp = null
	_district = load(DISTRICT).instantiate()
	root.add_child(_district)
	# Diagnóstico: aislar el coste del director de simulación.
	if OS.get_environment("SIN_DIRECTOR") == "1":
		var director := _district.get_node_or_null("SimDirector")
		if director != null:
			director.free()
	# Diagnóstico: medir la física sin una de las dos poblaciones.
	for grupo in ["pedestrians", "traffic"]:
		if OS.get_environment("SIN_" + grupo.to_upper()) == "1":
			for nodo in _district.get_tree().get_nodes_in_group(grupo).duplicate():
				nodo.free()
	if OS.get_environment("SIN_SCRIPTS") == "1":
		for grupo in ["pedestrians", "traffic"]:
			for nodo in _district.get_tree().get_nodes_in_group(grupo).duplicate():
				_apagar_scripts(nodo)
	_env = (_district.get_node("WorldEnvironment") as WorldEnvironment).environment
	var daynight := _day_night()
	if daynight != null: daynight.set_process(true)


## Diagnóstico: deja los cuerpos quietos en la escena y apaga sus scripts.
func _apagar_scripts(nodo: Node) -> void:
	nodo.set_physics_process(false); nodo.set_process(false)
	for hijo in nodo.get_children():
		if hijo is Node3D and not (hijo is VehicleWheel3D): _apagar_scripts(hijo)


func _apply_time(seconds: float) -> void:
	var daynight := _day_night()
	if daynight != null:
		daynight.set_time(seconds)


func _day_night() -> Node:
	if _daynight == null or not is_instance_valid(_daynight):
		_daynight = root.get_node_or_null("DayNight")
	return _daynight


func _free_car() -> void:
	if _car != null and is_instance_valid(_car): _car.free()
	_car = null


func _clear_scene() -> void:
	_free_car()
	if _temp != null: _temp.free(); _temp = null
	if _district != null: _district.free(); _district = null


func _close_step() -> void:
	var sorted := _frames.duplicate()
	sorted.sort()
	var count := sorted.size()
	var mean := 0.0
	for frame in _frames:
		mean += frame
	mean /= maxf(float(count), 1.0)
	var row := {
		"nombre": _steps[_step][0],
		"medio": mean,
		"p99": sorted[clampi(int(ceil(count * 0.99)) - 1, 0, count - 1)],
		"max": sorted[count - 1],
		"dibujos": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objetos": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"ram": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"fisica": _physics_sum / maxf(float(_physics_count), 1.0) * 1000.0,
	}
	_data.append(row)
	print(_line(row))
	_step += 1
	if _step >= _steps.size():
		_report()
	else:
		_start_step()


func _line(row: Dictionary) -> String:
	return "%s | medio %.2f ms (%.0f fps) | p99 %.2f | máx %.2f | %d dibujos | %d objetos | VRAM %.0f MB | RAM %.0f MB | física %.2f ms" % [
		row["nombre"], row["medio"], 1000.0 / row["medio"], row["p99"], row["max"],
		row["dibujos"], row["objetos"], row["vram"], row["ram"], row["fisica"]]


func _report() -> void:
	print("== criterio de 60 fps: p99 ≤ 16.7 ms y media ≤ 12 ms")
	for row in _data:
		var ok: bool = row["p99"] <= 16.7 and row["medio"] <= 12.0
		print("%s %s (p99 %.2f, medio %.2f ms)" % [
			"CUMPLE   " if ok else "NO CUMPLE", row["nombre"], row["p99"], row["medio"]])
	var stress: Array[Dictionary] = []
	for row in _data:
		if String(row["nombre"]).ends_with(STRESS_NAME): stress.append(row)
	_block_cost("vista aérea", stress)
	_block_cost("a pie de calle", _stress_rows("calle"))
	print("construcción por manzana: %.1f ms (la última escena de estrés)" % _build_ms)
	print("fin del probe")


func _stress_rows(suffix: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row in _data:
		if String(row["nombre"]).ends_with(suffix): rows.append(row)
	return rows


func _block_cost(label: String, rows: Array[Dictionary]) -> void:
	if rows.size() < 2:
		return
	var first: Dictionary = rows[0]
	var last: Dictionary = rows[rows.size() - 1]
	var extra := 96.0
	print("coste por manzana %s: %.3f ms | %.1f dibujos | %.2f MB VRAM | %.2f MB RAM" % [
		label, (last["medio"] - first["medio"]) / extra,
		(last["dibujos"] - first["dibujos"]) / extra,
		(last["vram"] - first["vram"]) / extra,
		(last["ram"] - first["ram"]) / extra])
