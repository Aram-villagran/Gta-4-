extends SceneTree
## Fase 2A: capturas de aspecto del distrito en día, noche y tormenta.
## Se ejecuta EN VENTANA (necesita render), nunca con --headless:
##   GODOT --path . -s res://tools/capture_views.gd

const DISTRICT := "res://scenes/world/district_01.tscn"
## Carpeta de usuario del proyecto: la ruta absoluta sale en el resumen final.
const SHOTS_DIR := "user://shots"
const DAY_TIME := 120.0
const NIGHT_TIME := 330.0
const FRAMES_SETTLE := 40
const FRAMES_AFTER_SET := 30
const FRAMES_STORM := 150

var _frames := 0
var _stage := 0
var _scene: Node = null
var _day_night: Node = null
var _weather: Node = null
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
	# El autoload DayNight vive en /root cuando el proyecto corre en ventana.
	_day_night = root.get_node_or_null("DayNight")
	if _day_night == null or not _day_night.has_method("set_time"):
		print("AVISO: DayNight no disponible; se omiten los cambios de hora")
		_day_night = null


func _process(_delta: float) -> bool:
	_frames += 1
	match _stage:
		0:
			# Dejar que el distrito se construya y se dibuje antes de tocar la luz.
			if _frames >= FRAMES_SETTLE:
				_set_time(DAY_TIME, "día")
				_frames = 0
				_stage = 1
		1:
			if _frames >= FRAMES_AFTER_SET:
				_capture("dia.png")
				_set_time(NIGHT_TIME, "noche")
				_frames = 0
				_stage = 2
		2:
			if _frames >= FRAMES_AFTER_SET:
				var night_img := _capture("noche.png")
				_report_black("noche.png", night_img)
				_start_storm()
				_frames = 0
				_stage = 3
		3:
			if _frames >= FRAMES_STORM:
				var rain_img := _capture("lluvia.png")
				_report_black("lluvia.png", rain_img)
				_finish()
				return true
	return false


func _set_time(seconds: float, label: String) -> void:
	if _day_night == null:
		return
	_day_night.call("set_time", seconds)
	print("hora → ", seconds, " s (", label, ")")


func _start_storm() -> void:
	_weather = get_first_node_in_group("weather_system")
	if _weather == null:
		print("AVISO: sin WeatherSystem; lluvia.png saldrá sin tormenta")
		return
	if not _weather.has_method("set_storm"):
		print("AVISO: WeatherSystem.set_storm no existe; se omite la tormenta")
		return
	_weather.call("set_storm", true)
	print("tormenta activada")


func _capture(file: String) -> Image:
	var path := SHOTS_DIR + "/" + file
	# La textura del viewport contiene el último frame dibujado; las esperas
	# previas garantizan que ya refleje el cambio de luz o de clima.
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		print("FALLO ", path, ": imagen de viewport vacía")
		_summary.append(file + ": FALLO (imagen vacía)")
		return null
	var err := image.save_png(path)
	if err == OK:
		print("OK ", path, " (", image.get_width(), "x", image.get_height(), ")")
		_summary.append(file + ": OK")
	else:
		print("FALLO ", path, ": ", error_string(err))
		_summary.append(file + ": FALLO (" + error_string(err) + ")")
	return image


func _report_black(file: String, image: Image) -> void:
	var pct := _black_percent(image)
	if pct < 0.0:
		print("negro ", file, ": no medible")
		_summary.append(file + " negro: no medible")
		return
	print("negro ", file, ": ", "%.3f" % pct, " %")
	_summary.append("%s negro: %.3f %%" % [file, pct])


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
