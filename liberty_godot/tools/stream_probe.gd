extends SceneTree
## Criterio de la fase 2B: recorrido recto a 120 km/h cruzando manzanas.
## Se ejecuta EN VENTANA (con --headless solo vale el ciclo de vida, no el render):
##   GODOT --path . -s res://tools/stream_probe.gd
## Cinco vueltas por la calle z = -475, 2 s de calentamiento y 8 s de muestra
## en cada una (~60 s). No tocar ni minimizar la ventana mientras corre.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Report := preload("res://tools/stream_probe_report.gd")
const DISTRICT := "res://scenes/world/district_01.tscn"
const SEDAN := "res://scenes/vehicle/sedan.tscn"

## Calle horizontal z = -475 (entre las filas -9 y -8): 1 km recto fuera del
## núcleo, con manzanas a ambos lados. Se recorre hacia +X desde x = -490:
## 8 s a 120 km/h son 266 m, más de cuatro manzanas. (x = -475 no es calle,
## es el centro de la columna -8, z = -525 es la calle del borde norte.)
const ROUTE_Z := -475.0
const START_X := -490.0
const YAW := -PI / 2.0
const KMH := 120.0
const WARMUP := 2.0
const SAMPLE := 8.0
const LAPS := 5
const PLAYER_AWAY := Vector3(-150.0, 1.0, 45.0)
## Un chunk nuevo a menos de 200 m de la cámara es una aparición visible.
const VISIBLE_RADIUS := 200.0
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
			if is_instance_valid(_car):
				_sample_end = _car.global_position
			if _lap_time >= SAMPLE:
				_close_lap()
	return false

## El sedán mantiene recta y velocidad fija (medida de render, no de física).
func _physics_process(_delta: float) -> bool:
	if not is_instance_valid(_car):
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
	_ensure_car()
	_car.global_transform = Transform3D(Basis(Vector3.UP, YAW),
		Vector3(START_X, 1.0, ROUTE_Z))
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_forget_impact()
	_rig.call("set_target", _car, false)
	_state = State.SETTLE

## Un choque real con el tráfico puede destruir el sedán: VehicleHealth recicla la
## chatarra a los 20 s, más de lo que dura una vuelta. Cada vuelta empieza con un
## coche vivo para que la referencia nunca caduque a mitad de la muestra.
func _ensure_car() -> void:
	if is_instance_valid(_car):
		if not _car.is_in_group(&"wrecks"):
			return
		_car.queue_free()
	_car = load(SEDAN).instantiate()
	root.add_child(_car)

## La velocidad se impone de golpe: sin esto CrashDamage lee 33 m/s en un tick
## como un choque (113 de daño), el coche arde y la vuelta 3 usa un nodo liberado.
func _forget_impact() -> void:
	var extras := _car.get_node_or_null(^"VehicleExtras")
	if extras != null:
		extras.call("reset_impact")

## Espera a que el streaming termine de cargar tras el teletransporte, solo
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
	_forget_impact()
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
	var row := Report.lap_row(_frames, _process_sum, _physics_sum)
	row.merge({
		"lap": _lap + 1,
		"distancia": absf(_sample_end.x - _sample_start.x),
		"apariciones": _appear,
		"frustum": _frustum_new,
		"nuevos": _new_total,
		"dist_min": _min_new_dist,
		"manzanas": absi(CityConfig.chunk_at(_sample_end).x - CityConfig.chunk_at(_sample_start).x) + 1,
	})
	_rows.append(row)
	print(Report.line(row))
	_lap += 1
	if _lap >= LAPS:
		Report.verdict(_rows)
		_state = State.DONE
		quit()
		return
	_start_lap()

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
