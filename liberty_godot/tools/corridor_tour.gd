extends SceneTree
## Vuelta por el corredor montado: una captura por parada con draw calls y ms de CPU y GPU.
##   godot --path liberty_godot --resolution 1920x1080 --disable-vsync --script res://tools/corridor_tour.gd \
##     -- --out=C:/ruta/prefijo [--only=nombre,nombre] [--drive]
## Con --drive mide además los tirones del streaming recorriendo 2 km a 60 m/s.
## Con --solo retira tráfico, gente, policía y emergencias: queda el costo del mundo.

const SCENE := "res://scenes/world/corridor.tscn"
## Nombre -> posición, mirada y si es de noche.
const STOPS: Dictionary[String, Array] = {
	"inicio": [Vector3.ZERO, Vector3.ZERO, false],
	"catedral": [Vector3(47.0, 1.85, 5352.0), Vector3(50.0, 14.0, 5290.0), false],
	"puerta": [Vector3(14.0, 1.85, 3475.0), Vector3(0.0, 10.0, 3400.0), false],
	"presa": [Vector3(-455.0, 2.6, 4950.0), Vector3(-620.0, 2.0, 4850.0), false],
	"caseta": [Vector3(9.0, 1.85, 2075.0), Vector3(0.0, 5.0, 2000.0), false],
	"carretera": [Vector3(6.0, 1.85, 1000.0), Vector3(3.0, 4.0, 800.0), false],
	"la_x": [Vector3(-255.0, 1.85, -4225.0), Vector3(-310.0, 26.0, -4300.0), false],
	"puente": [Vector3(5.0, 7.0, -4715.0), Vector3(0.0, 4.0, -4860.0), false],
	"el_paso": [Vector3(6.0, 1.85, -5290.0), Vector3(12.0, 18.0, -5450.0), false],
	"noche_armas": [Vector3(20.0, 1.85, 5470.0), Vector3(45.0, 6.0, 5380.0), true],
	"noche_el_paso": [Vector3(6.0, 1.85, -5290.0), Vector3(12.0, 18.0, -5450.0), true],
}
## Lo que se queda con --solo.
const WORLD: Array[StringName] = [&"WorldEnvironment", &"Sun", &"Moon", &"ClubEntrance", &"Player",
	&"SedanA", &"CameraRig", &"HUD", &"CityStreaming"]
const WARM := 45
const SAMPLE := 60
const DAY_TIME := 80.0
const NIGHT_TIME := 330.0

var _out := "user://tour"
var _names: Array[String] = []
var _paradas: Dictionary[String, Array] = STOPS.duplicate()
var _drive := false
var _solo := false


func _initialize() -> void:
	_names.assign(STOPS.keys())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_names.assign(arg.trim_prefix("--only=").split(","))
		elif arg.begins_with("--at="):
			_mira(arg.trim_prefix("--at="))
		elif arg == "--drive":
			_drive = true
		elif arg == "--solo":
			_solo = true
	_run()


## Paradas sueltas: --at=nombre:x,y,z>x,y,z+nombre:... (ojo y punto de mira).
func _mira(texto: String) -> void:
	_names.clear()
	for parada in texto.split("+"):
		var nombre := parada.get_slice(":", 0)
		var ojo := parada.get_slice(":", 1).get_slice(">", 0).split_floats(",")
		var mira := parada.get_slice(">", 1).split_floats(",")
		_paradas[nombre] = [Vector3(ojo[0], ojo[1], ojo[2]), Vector3(mira[0], mira[1], mira[2]), false]
		_names.append(nombre)


func _run() -> void:
	var started := Time.get_ticks_msec()
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	var stream := current_scene.get_node("CityStreaming")
	print("ARRANQUE %d ms, %d celdas cercanas" % [Time.get_ticks_msec() - started, stream.loaded_chunk_count()])
	if _solo:
		for node in current_scene.get_children():
			if not WORLD.has(node.name):
				node.free()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 14000.0
	current_scene.add_child(camera)
	for stop in _names:
		await _visit(stop, camera, stream)
	if _drive:
		await _drive_along(camera, stream)
	quit()


func _visit(stop: String, camera: Camera3D, stream: Node) -> void:
	var data: Array = _paradas[stop]
	var player_view: bool = data[0] == Vector3.ZERO
	for layer in current_scene.find_children("*", "CanvasLayer", true, false):
		layer.visible = player_view
	root.get_node("DayNight").set_time(NIGHT_TIME if data[2] else DAY_TIME)
	if not player_view:
		camera.look_at_from_position(data[0], data[1])
		camera.reset_physics_interpolation()
		camera.make_current()
	for i in WARM:
		await process_frame
	while not stream.is_settled():
		await process_frame
	await _measure(stop)
	root.get_texture().get_image().save_png("%s_%s.png" % [_out, stop])


func _measure(stop: String) -> void:
	var view := root.get_viewport_rid()
	var cpu := 0.0
	var gpu := 0.0
	var from := Time.get_ticks_usec()
	for i in SAMPLE:
		await process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
	var frame := (Time.get_ticks_usec() - from) / 1000.0 / SAMPLE
	print("PARADA %-14s cuadro %.1f ms, gpu %.1f, cpu dibujo %.1f, visibles %d draws, sombras %d, primitivas %d k" % [
		stop, frame, gpu / SAMPLE, cpu / SAMPLE,
		_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])


func _info(type: int, what: int) -> int:
	return root.get_render_info(type, what)


func _drive_along(camera: Camera3D, stream: Node) -> void:
	var z := 5600.0
	var missing := 0
	var frames := 0
	var times := PackedFloat32Array()
	# El salto hasta la salida es carga síncrona: queda fuera de la medida.
	camera.look_at_from_position(Vector3(4.0, 1.6, z), Vector3(4.0, 3.0, z - 50.0))
	for i in 30:
		await process_frame
	var last := Time.get_ticks_usec()
	while z > 3600.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var step := (now - last) / 1.0e6
		last = now
		times.append(step * 1000.0)
		if step > 0.0166:
			print("TIRÓN %.1f ms en z %.0f" % [step * 1000.0, z])
		z -= 60.0 * minf(step, 0.05)
		camera.look_at_from_position(Vector3(4.0, 1.6, z), Vector3(4.0, 3.0, z - 50.0))
		var cell: Vector2i = stream.center_chunk()
		missing += int(not stream.has_chunk(cell.x, cell.y) or not stream.has_ground(camera.position))
		frames += 1
	times.sort()
	print("RECORRIDO 2 km a 60 m/s: %d cuadros, mediana %.1f ms, p99 %.1f, máximo %.1f, cuadros sin celda o suelo %d" % [
		frames, times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], missing])
