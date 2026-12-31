extends SceneTree
## Capturas de revisión del corredor con streaming activo: calle y vista aérea de
## Chihuahua, noche, presa El Rejón, Carretera 45, Juárez, puente y El Paso.
## Se ejecuta EN VENTANA (necesita render), nunca con --headless:
##   GODOT --path . -s res://tools/capture_city.gd

const DISTRICT := "res://scenes/world/corridor.tscn"
## Carpeta de usuario del proyecto: la ruta absoluta sale en el resumen final.
const SHOTS_DIR := "user://shots"
const DAY_TIME := 120.0
const NIGHT_TIME := 330.0
const FRAMES_BOOT := 30
## Mínimo de cuadros tras cada salto para que el streaming se asiente.
const FRAMES_SETTLE := 40
## Tope de espera si CityStreaming no llega a is_settled(): se captura igual.
const FRAMES_SETTLE_MAX := 900
## Porcentaje de píxeles negros puros a partir del cual se avisa.
const BLACK_LIMIT := 99.5

## Cada vista fija la hora, la posición y el objetivo de la cámara libre.
var _views: Array[Dictionary] = [
	{
		"file": "chihuahua_dia.png",
		"pos": Vector3(47.0, 1.85, 5352.0),
		"target": Vector3(50.0, 14.0, 5290.0),
		"time": DAY_TIME,
	},
	{
		"file": "chihuahua_aerea.png",
		"pos": Vector3(160.0, 180.0, 5700.0),
		"target": Vector3(0.0, 0.0, 5300.0),
		"time": DAY_TIME,
	},
	{
		"file": "chihuahua_noche.png",
		"pos": Vector3(20.0, 1.85, 5470.0),
		"target": Vector3(45.0, 6.0, 5380.0),
		"time": NIGHT_TIME,
	},
	{
		"file": "presa_el_rejon.png",
		"pos": Vector3(-455.0, 2.6, 4950.0),
		"target": Vector3(-620.0, 2.0, 4850.0),
		"time": DAY_TIME,
	},
	{
		"file": "carretera_45.png",
		"pos": Vector3(6.0, 1.85, 1000.0),
		"target": Vector3(3.0, 4.0, 800.0),
		"time": DAY_TIME,
	},
	{
		"file": "juarez_la_x.png",
		"pos": Vector3(-255.0, 1.85, -4225.0),
		"target": Vector3(-310.0, 26.0, -4300.0),
		"time": DAY_TIME,
	},
	{
		"file": "puente.png",
		"pos": Vector3(5.0, 7.0, -4715.0),
		"target": Vector3(0.0, 4.0, -4860.0),
		"time": DAY_TIME,
	},
	{
		"file": "el_paso_dia.png",
		"pos": Vector3(6.0, 1.85, -5290.0),
		"target": Vector3(12.0, 18.0, -5450.0),
		"time": DAY_TIME,
	},
	{
		"file": "el_paso_noche.png",
		"pos": Vector3(6.0, 1.85, -5290.0),
		"target": Vector3(12.0, 18.0, -5450.0),
		"time": NIGHT_TIME,
	},
]

var _frames := 0
var _view := -1
var _camera: Camera3D = null
var _scene: Node = null
var _streaming: Node = null
var _day_night: Node = null
var _summary: Array[String] = []


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var err := DirAccess.make_dir_recursive_absolute(SHOTS_DIR)
	if err != OK and err != ERR_ALREADY_EXISTS:
		print("FALLO: no se pudo crear ", SHOTS_DIR, " (", error_string(err), ")")
	var packed: PackedScene = load(DISTRICT)
	if packed == null:
		print("FALLO: no se pudo cargar ", DISTRICT)
		quit()
		return
	_scene = packed.instantiate()
	root.add_child(_scene)
	_streaming = _scene.get_node_or_null("CityStreaming")
	if _streaming == null or not _streaming.has_method("is_settled"):
		print("AVISO: CityStreaming sin is_settled(); se esperan solo ",
			FRAMES_SETTLE, " cuadros por vista")
		_streaming = null
	# El autoload DayNight vive en /root cuando el proyecto corre en ventana.
	_day_night = root.get_node_or_null("DayNight")
	if _day_night == null or not _day_night.has_method("set_time"):
		print("AVISO: DayNight no disponible; se omiten los cambios de hora")
		_day_night = null
	_camera = Camera3D.new()
	_camera.name = "CaptureCamera"
	_camera.fov = 68.0
	_camera.far = 2000.0
	root.add_child(_camera)


func _process(_delta: float) -> bool:
	_frames += 1
	if _view < 0:
		# Dejar que la escena y el streaming arranquen antes de la primera vista.
		if _frames >= FRAMES_BOOT:
			_next_view()
		return false
	if _frames < FRAMES_SETTLE or not _settled():
		if _frames < FRAMES_SETTLE_MAX:
			return false
		print("AVISO: streaming sin asentar en ", _views[_view]["file"],
			" tras ", _frames, " cuadros; se captura igual")
	_capture(_views[_view]["file"])
	_next_view()
	return false


func _next_view() -> void:
	_view += 1
	_frames = 0
	if _view >= _views.size():
		_finish()
		return
	var view: Dictionary = _views[_view]
	print("vista → ", view["file"])
	_apply_view(view)


func _apply_view(view: Dictionary) -> void:
	if _day_night != null:
		var hour := float(view.get("time", -1.0))
		if hour >= 0.0:
			_day_night.call("set_time", hour)
			print("hora → ", hour, " s")
	_camera.global_position = view["pos"]
	_camera.look_at(view["target"], Vector3.UP)
	# La cámara propia manda en cada vista: el streaming sigue su posición.
	_camera.current = true


## true cuando CityStreaming ya no tiene manzanas ni lotes pendientes.
func _settled() -> bool:
	if _streaming == null:
		return true
	return bool(_streaming.call("is_settled"))


func _capture(file: String) -> void:
	# Forzar un dibujo para que la textura del viewport refleje la última vista.
	RenderingServer.force_draw()
	var path := SHOTS_DIR + "/" + file
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		print("FALLO ", file, ": imagen de viewport vacía")
		_summary.append(file + ": FALLO (imagen vacía)")
		return
	var err := image.save_png(path)
	if err != OK:
		print("FALLO ", file, ": ", error_string(err))
		_summary.append(file + ": FALLO (" + error_string(err) + ")")
		return
	print("CAPTURA ", file, " → ", path, " (", image.get_width(), "x",
		image.get_height(), ")")
	var pct := _black_percent(image)
	if pct < 0.0:
		print("negro ", file, ": no medible")
		_summary.append(file + ": OK (negro no medible)")
	elif pct >= BLACK_LIMIT:
		print("AVISO: ", file, " sale totalmente negra (", "%.2f" % pct, " %)")
		_summary.append("%s: AVISO (negra, %.2f %%)" % [file, pct])
	else:
		print("negro ", file, ": ", "%.3f" % pct, " %")
		_summary.append("%s: OK (negro %.2f %%)" % [file, pct])


func _black_percent(image: Image) -> float:
	if image == null or image.is_empty():
		return -1.0
	if image.is_compressed():
		if image.decompress() != OK:
			return -1.0
	# RGBA8 permite recorrer la memoria de 4 en 4 bytes sin decodificar píxeles.
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	if data.size() < 4:
		return 0.0
	var total := data.size() / 4
	var black := 0
	for i in range(0, data.size(), 4):
		if data[i] == 0 and data[i + 1] == 0 and data[i + 2] == 0:
			black += 1
	return 100.0 * float(black) / float(total)


func _finish() -> void:
	print("--- resumen capturas ---")
	for line in _summary:
		print(line)
	print("directorio: ", ProjectSettings.globalize_path(SHOTS_DIR))
	quit()
