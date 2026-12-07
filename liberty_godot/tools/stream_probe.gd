extends SceneTree
## Criterio de la fase 2B: recorrido recto a 120 km/h cruzando manzanas.
## Se ejecuta EN VENTANA (sin --headless):
##   GODOT --path . -s res://tools/stream_probe.gd
## Tres vueltas por la calle z = -475, 2 s de calentamiento y 8 s de muestra
## en cada una (~40 s). No tocar ni minimizar la ventana mientras corre.

const CityConfig := preload("res://scripts/world/city_config.gd")
const DISTRICT := "res://scenes/world/district_01.tscn"
const SEDAN := "res://scenes/vehicle/sedan.tscn"

## Calle horizontal z = -475 (entre las filas -9 y -8): 1 km recto fuera del
## núcleo, con manzanas a ambos lados. Se recorre hacia +X desde x = -490:
## 8 s a 120 km/h son 266 m, más de cuatro manzanas. (x = -475 no es calle,
## es el centro de la columna -8; z = -525 es la calle del borde norte.)
const ROUTE_Z := -475.0
const START_X := -490.0
const YAW := -PI / 2.0
const KMH := 120.0
const WARMUP := 2.0
const SAMPLE := 8.0
const LAPS := 3
const PLAYER_AWAY := Vector3(-150.0, 1.0, 45.0)
## Un chunk nuevo a menos de 200 m de la cámara es una aparición visible.
const VISIBLE_RADIUS := 200.0
const MEMORY_TOLERANCE := 40.0
const P99_LIMIT := 16.7
const MAX_LIMIT := 33.0
## Tras un teletransporte, esperar a que el streaming se asiente.
const SETTLE_GRACE := 0.5
const SETTLE_MAX := 8.0

enum State { BOOT, SETTLE, WARMUP, SAMPLE, DONE }

var _state := State.BOOT
var _district: Node = null
var _streaming = null
var _rig = null
var _camera: Camera3D = null
var _car: VehicleBody3D = null
var _speed := 0.0
var _frozen := true
var _lap := 0
var _settle_time := 0.0
var _settle_grace := 0.0
var _lap_time := 0.0
var _frames: PackedFloat64Array = []
var _process_sum := 0.0
var _physics_sum := 0.0
var _known: Dictionary = {}
var _appear := 0
var _frustum_new := 0
var _new_total := 0
var _min_new_dist := INF
var _sample_start := Vector3.ZERO
var _sample_end := Vector3.ZERO
var _rows: Array[Dictionary] = []

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_title("LIBERTY · streaming 2B (no tocar)")
	Engine.max_fps = 0
	_speed = KMH / 3.6
	print("GPU: %s" % RenderingServer.get_video_adapter_name())
	print("CPU: %s | ventana: %s" % [OS.get_processor_name(), DisplayServer.window_get_size()])
	print("recorrido: z = %.0f, de x = %.0f hacia +X a %.0f km/h" % [
		ROUTE_Z, START_X, KMH])

func _process(delta: float) -> bool:
	match _state:
		State.BOOT:
			_boot()
			_start_lap()
		State.SETTLE:
			_tick_settle(delta)
		State.WARMUP:
			_track_chunks()
			_lap_time += delta
			if _lap_time >= WARMUP:
				_begin_sample()
		State.SAMPLE:
			_track_chunks()
			_lap_time += delta
			_frames.append(delta * 1000.0)
			_process_sum += Performance.get_monitor(
				Performance.TIME_PROCESS) * 1000.0
			_physics_sum += Performance.get_monitor(
				Performance.TIME_PHYSICS_PROCESS) * 1000.0
			if _lap_time >= SAMPLE:
				_sample_end = _car.global_position
				_close_lap()
	return false

## El sedán mantiene recta y velocidad fija (medida de render, no de física).
func _physics_process(_delta: float) -> bool:
	if _car == null or not is_instance_valid(_car):
		return false
	_car.global_rotation = Vector3(0.0, YAW, 0.0)
	var velocity := _car.linear_velocity
	if _frozen:
		velocity.x = 0.0
		velocity.z = 0.0
		_car.angular_velocity = Vector3.ZERO
	else:
		velocity.x = -sin(YAW) * _speed
		velocity.z = -cos(YAW) * _speed
	_car.linear_velocity = velocity
	return false

func _boot() -> void:
	_district = load(DISTRICT).instantiate()
	root.add_child(_district)
	var player := _district.get_node("Player") as Node3D
	player.global_position = PLAYER_AWAY
	player.rotation = Vector3.ZERO
	_streaming = _district.get_node("CityStreaming")
	_rig = _district.get_node("CameraRig")
	_camera = _district.get_node("CameraRig/SpringArm3D/Camera3D") as Camera3D
	_car = load(SEDAN).instantiate()
	root.add_child(_car)

func _start_lap() -> void:
	_lap_time = 0.0
	_settle_time = 0.0
	_settle_grace = 0.0
	_frozen = true
	_known.clear()
	_appear = 0
	_frustum_new = 0
	_new_total = 0
	_min_new_dist = INF
	if _car != null and is_instance_valid(_car):
		_car.global_transform = Transform3D(Basis(Vector3.UP, YAW),
			Vector3(START_X, 1.0, ROUTE_Z))
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_rig.call("set_target", _car, false)
	_state = State.SETTLE

## Espera a que el streaming termine de cargar tras el teletransporte; solo
## entonces empieza a contar el calentamiento.
func _tick_settle(delta: float) -> void:
	_settle_time += delta
	if _settle_time < SETTLE_GRACE:
		return
	if bool(_streaming.call("is_settled")):
		_settle_grace += delta
	else:
		_settle_grace = 0.0
	if _settle_grace >= SETTLE_GRACE:
		_begin_warmup()
	elif _settle_time >= SETTLE_MAX:
		print("  aviso: el streaming no se asentó en %.0f s" % SETTLE_MAX)
		_begin_warmup()

func _begin_warmup() -> void:
	_known = _present_chunks()
	_appear = 0
	_frustum_new = 0
	_new_total = 0
	_min_new_dist = INF
	_lap_time = 0.0
	_frozen = false
	_state = State.WARMUP
	print("· vuelta %d · chunks cargados al empezar: %d" % [
		_lap + 1, int(_streaming.call("loaded_chunk_count"))])

func _begin_sample() -> void:
	_lap_time = 0.0
	_sample_start = _car.global_position
	_frames = PackedFloat64Array()
	_process_sum = 0.0
	_physics_sum = 0.0
	_state = State.SAMPLE

func _close_lap() -> void:
	var count := _frames.size()
	var mean := 0.0
	var p99 := 0.0
	var max_ms := 0.0
	if count > 0:
		var sorted := _frames.duplicate()
		sorted.sort()
		for frame in _frames:
			mean += frame
		mean /= float(count)
		p99 = sorted[clampi(int(ceil(count * 0.99)) - 1, 0, count - 1)]
		max_ms = sorted[count - 1]
	var divisor := maxf(float(count), 1.0)
	var col_from := CityConfig.chunk_at(_sample_start).x
	var col_to := CityConfig.chunk_at(_sample_end).x
	var row := {
		"lap": _lap + 1,
		"medio": mean,
		"p99": p99,
		"max": max_ms,
		"dibujos": int(Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objetos": int(Performance.get_monitor(
			Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"vram": Performance.get_monitor(
			Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"ram": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"proceso": _process_sum / divisor,
		"fisica": _physics_sum / divisor,
		"distancia": absf(_sample_end.x - _sample_start.x),
		"apariciones": _appear,
		"frustum": _frustum_new,
		"nuevos": _new_total,
		"dist_min": _min_new_dist,
		"manzanas": absi(col_to - col_from) + 1,
	}
	_rows.append(row)
	print(_line(row))
	_lap += 1
	if _lap >= LAPS:
		_report()
		_state = State.DONE
		return
	_start_lap()

func _line(row: Dictionary) -> String:
	return "vuelta %d | medio %.2f ms (%.0f fps) | p99 %.2f | máx %.2f | %d dibujos | %d objetos | VRAM %.0f MB | RAM %.0f MB | proceso %.2f ms | física %.2f ms | %d manzanas | %d apariciones" % [
		row["lap"], row["medio"], 1000.0 / maxf(float(row["medio"]), 0.001),
		row["p99"], row["max"], row["dibujos"], row["objetos"], row["vram"],
		row["ram"], row["proceso"], row["fisica"], row["manzanas"],
		row["apariciones"]]

## Nombres de los chunks vivos bajo CityStreaming (Chunk_<col>_<row>).
func _present_chunks() -> Dictionary:
	var present: Dictionary = {}
	for child in _streaming.get_children():
		var chunk_name := String(child.name).get_slice("@", 0)
		if chunk_name.begins_with("Chunk_"):
			present[chunk_name] = true
	return present

## Un chunk que no estaba al empezar el cuadro anterior acaba de añadirse.
func _track_chunks() -> void:
	var present := _present_chunks()
	for chunk_name in present:
		if not _known.has(chunk_name):
			_register_chunk(chunk_name)
	_known = present

func _register_chunk(chunk_name: String) -> void:
	var parts := chunk_name.split("_")
	if parts.size() != 3:
		return
	var center := CityConfig.block_center(int(parts[1]), int(parts[2]))
	var distance := _camera_position().distance_to(center)
	_new_total += 1
	_min_new_dist = minf(_min_new_dist, distance)
	if distance < VISIBLE_RADIUS:
		_appear += 1
		print("  APARICIÓN %.0f m: %s" % [distance, chunk_name])
	elif _camera != null and is_instance_valid(_camera) \
			and _camera.is_position_in_frustum(center):
		_frustum_new += 1

func _camera_position() -> Vector3:
	if _camera != null and is_instance_valid(_camera):
		return _camera.global_position
	if _car != null and is_instance_valid(_car):
		return _car.global_position
	return Vector3.ZERO

func _report() -> void:
	var first: Dictionary = _rows[0]
	var last: Dictionary = _rows[_rows.size() - 1]
	var ram_delta := float(last["ram"]) - float(first["ram"])
	var vram_delta := float(last["vram"]) - float(first["vram"])
	var stable := ram_delta <= MEMORY_TOLERANCE \
		and vram_delta <= MEMORY_TOLERANCE
	print("== memoria: vuelta %d − vuelta 1: RAM %+.1f MB | VRAM %+.1f MB (tope %.0f MB) → %s" % [
		int(last["lap"]), ram_delta, vram_delta, MEMORY_TOLERANCE,
		"estable" if stable else "FALLO"])
	for row in _rows:
		var frame_ok := float(row["p99"]) <= P99_LIMIT \
			and float(row["max"]) <= MAX_LIMIT \
			and int(row["apariciones"]) == 0
		var memory_ok := int(row["lap"]) < LAPS or stable
		var memory_text := "referencia" if int(row["lap"]) < LAPS \
			else ("estable" if stable else "FALLO")
		print("%s vuelta %d | p99 %.2f ms (tope %.1f) | máx %.2f ms (tope %.0f) | apariciones %d | memoria %s" % [
			"CUMPLE   " if frame_ok and memory_ok else "NO CUMPLE",
			row["lap"], row["p99"], P99_LIMIT, row["max"], MAX_LIMIT,
			row["apariciones"], memory_text])
		print("           %.0f m recorridos, %d manzanas | %d chunks nuevos, el más cercano a %.0f m | %d nuevos en el frustum" % [
			row["distancia"], row["manzanas"], row["nuevos"],
			-1.0 if float(row["dist_min"]) == INF else float(row["dist_min"]),
			row["frustum"]])
	var all_ok := stable
	for row in _rows:
		if float(row["p99"]) > P99_LIMIT or float(row["max"]) > MAX_LIMIT \
				or int(row["apariciones"]) > 0:
			all_ok = false
	print("== veredicto 2B: %s" % ("CUMPLE" if all_ok else "NO CUMPLE"))
	quit()
