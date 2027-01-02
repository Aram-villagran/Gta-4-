extends SceneTree
## Puerta de fluidez: el juego completo a 1920x1080 sin vsync, con el jugador al volante,
## cinco tramos de 30 s ("costura" cruza z 3900). Solo se descartan el arranque y los segundos de cada reubicación.
##   godot --path liberty_godot --resolution 1920x1080 --disable-vsync --script res://tools/corridor_gate.gd
## Opciones tras "--": --segundos=N --tramos=chihuahua,puente --modo=N (WindowMode) --foto=C:/ruta/prefijo
##   --off=trafico,peatones,policia,hud,slice7,sombras,mundo,emergencias,audio (perfil por eliminación)
## Con "-d" en la línea y --perfil imprime además el costo por función (falsea los tiempos del tramo)

const SCENE := "res://scenes/world/corridor.tscn"
## Nombre -> salida (x del carril, z) y velocidad de crucero (m/s), siempre hacia el norte.
const LEGS: Dictionary[String, Array] = {
	"chihuahua": [6.75, 5570.0, 14.0],
	"carretera": [8.25, 1700.0, 25.0],
	"costura": [8.25, 4150.0, 20.0],
	"juarez_puente": [6.75, -4330.0, 14.0],
	"el_paso": [6.75, -4990.0, 14.0],
}
const OFF: Dictionary[String, Array] = {
	"policia": ["PoliceSpawner", "PoliceEscalation"],
	"hud": ["HUD"],
	"slice7": ["Slice7World"],
	"mundo": ["CityStreaming"],
	"emergencias": ["EmergencyServices", "WitnessSystem", "CrimeAcousticBridge"],
}
const START_WAIT := 6.0
const MOVE_WAIT := 3.0
const GOALS := {"media": 8.33, "p99": 11.5, "tiron": 16.6, "draws": 300, "cuerpos": 90}
## Chihuahua: Independencia -> Doblado -> Libertad, por el carril derecho.
const ROUTE_WAYPOINTS: Array[Vector3] = [
	Vector3(6.75, 0.0, 5207.0), Vector3(20.0, 0.0, 5201.75), Vector3(96.0, 0.0, 5201.75), Vector3(101.75, 0.0, 5192.0),
	Vector3(101.75, 0.0, 3907.0), Vector3(92.0, 0.0, 3898.25), Vector3(20.0, 0.0, 3898.25), Vector3(6.75, 0.0, 3898.25), Vector3(6.75, 0.0, 3888.0),
]
const LANE_SHIFT := 3.5
const LANE_CORRECT := 1.8
const CREEP := 0.3
const TURN_SPEED := 6.0


## Primer y último nodo de cada fase: entre ambos queda el tiempo de los scripts. Del último
## de física al primero de proceso queda el paso del motor (Jolt, transformaciones, huesos).
class Marca extends Node:
	var proceso := 0
	var fisica := 0
	var inicio: Marca = null
	var suma_proceso := 0.0
	var suma_fisica := 0.0
	var suma_motor := 0.0
	var pasos := 0

	func _process(_delta: float) -> void:
		proceso = Time.get_ticks_usec()
		if inicio != null: suma_proceso += (proceso - inicio.proceso) / 1000.0
		if inicio != null and fisica > 0: suma_motor += (inicio.proceso - fisica) / 1000.0
		fisica = 0

	func _physics_process(_delta: float) -> void:
		fisica = Time.get_ticks_usec()
		if inicio != null: suma_fisica += (fisica - inicio.fisica) / 1000.0
		pasos += 1

	func reset() -> void:
		suma_proceso = 0.0
		suma_fisica = 0.0
		suma_motor = 0.0
		pasos = 0


var _seconds := 30.0
var _names: Array[String] = []
var _off: PackedStringArray = []
## El juego abre en pantalla completa exclusiva (graphics_menu.gd): la puerta mide igual.
var _mode := DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
var _photo := ""
var _profile := false
var _car: VehicleBody3D = null
var _end: Marca = null
var _lane := 0.0
var _stuck := 0.0
var _failed := false
var _routed := false
var _route_leg := 0
var _lane_shift := 0.0
## Cuerpos de la escena, al día por señal: recorrer el árbol en plena medición la falseaba.
var _all_bodies: Array[Node] = []


func _initialize() -> void:
	_names.assign(LEGS.keys())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--segundos="): _seconds = float(arg.get_slice("=", 1))
		elif arg.begins_with("--tramos="): _names.assign(arg.get_slice("=", 1).split(","))
		elif arg.begins_with("--off="): _off = arg.get_slice("=", 1).split(",")
		elif arg.begins_with("--foto="): _photo = arg.get_slice("=", 1)
		elif arg == "--perfil": _profile = EngineDebugger.is_active()
		elif arg.begins_with("--modo="): _mode = int(arg.get_slice("=", 1))
	_run()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _mode >= 0: DisplayServer.window_set_mode(_mode)
	_car = current_scene.get_node("SedanA")
	await create_timer(START_WAIT * 0.5).timeout
	current_scene._enter_vehicle(_car)
	await create_timer(START_WAIT * 0.5).timeout
	_turn_off()
	_mount_marks()
	for kind: String in ["RigidBody3D", "CharacterBody3D"]:
		_all_bodies.append_array(current_scene.find_children("*", kind, true, false))
	node_added.connect(_on_added)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("PUERTA %s modo %d escala %.2f | descartado: arranque %.0f s y %.0f s tras cada reubicación | apagado: %s" % [
		root.size, DisplayServer.window_get_mode(), root.scaling_3d_scale, START_WAIT, MOVE_WAIT, ",".join(_off)])
	for leg in _names:
		await _place(leg)
		await _measure(leg)
	print("RESULTADO %s" % ("FALLO: alguna meta no se cumple" if _failed else "CUMPLE todas las metas"))
	quit(1 if _failed else 0)


func _mount_marks() -> void:
	var first := Marca.new()
	_end = Marca.new()
	_end.inicio = first
	first.process_priority = -100000
	first.process_physics_priority = -100000
	_end.process_priority = 100000
	_end.process_physics_priority = 100000
	root.add_child(first)
	root.add_child(_end)


func _turn_off() -> void:
	var director := current_scene.get_node("SimDirector")
	for key in _off:
		for title in OFF.get(key, []):
			current_scene.get_node(NodePath(title)).process_mode = Node.PROCESS_MODE_DISABLED
			current_scene.get_node(NodePath(title)).set("visible", false)
	for pool in [["trafico", director.cars], ["peatones", director.peds]]:
		if _off.has(pool[0]):
			for body in pool[1]: body.free()
			pool[1].clear()
	if _off.has("sombras"):
		for body in director.cars + director.peds:
			for mesh in body.find_children("*", "GeometryInstance3D", true, false):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _off.has("audio"): AudioServer.set_bus_mute(0, true)


func _place(leg: String) -> void:
	var spot: Array = LEGS[leg]
	_lane = spot[0]
	_routed = leg == "chihuahua"
	_route_leg = 0
	_lane_shift = 0.0
	_stuck = 0.0
	# Primero frena: un parón en seco al trasladar el coche lanzaría al jugador por el parabrisas.
	while _car.linear_velocity.length() > 1.0:
		_car.set_input_override(0.0, true, 0.0)
		await process_frame
	_car.global_transform = Transform3D(Basis.IDENTITY, Vector3(_lane, 1.0, spot[1]))
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.reset_physics_interpolation()
	current_scene.get_node("CityStreaming").settle_at(_car.global_position)
	var until := Time.get_ticks_msec() + int(MOVE_WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		_steer(spot[2], 1.0 / 60.0)


## Punto al que apuntar dentro de la ruta; el cambio de carril se mide desde la línea del tramo.
func _route_aim(here: Vector3, speed: float) -> Vector3:
	if _route_leg < ROUTE_WAYPOINTS.size() - 1 and Vector2(here.x - ROUTE_WAYPOINTS[_route_leg].x, here.z - ROUTE_WAYPOINTS[_route_leg].z).length() < 5.0:
		_route_leg += 1
		_lane_shift = 0.0
	var target: Vector3 = ROUTE_WAYPOINTS[_route_leg]
	var to_wp := Vector3(target.x - here.x, 0.0, target.z - here.z)
	var reach := minf(to_wp.length(), maxf(speed, 6.0) * 0.9)
	if _lane_shift < 1.0:
		return to_wp.normalized() * reach
	var prev: Vector3 = ROUTE_WAYPOINTS[_route_leg - 1] if _route_leg > 0 else Vector3(6.75, 0.0, 5570.0)
	var seg := (target - prev).normalized()
	var side := Vector3(-seg.z, 0.0, seg.x)
	return seg * reach + side * clampf((target - here).dot(side) - _lane_shift, -LANE_CORRECT, LANE_CORRECT)


## Piloto: sigue el carril o la ruta, frena ante lo que tenga delante y cambia de carril si se atasca.
func _steer(cruise: float, delta: float) -> void:
	var here := _car.global_position
	var ahead := -_car.global_basis.z
	var speed := _car.linear_velocity.length()
	var aim := Vector3(_lane, here.y, here.z - maxf(speed, 6.0) * 0.9) - here
	var top := cruise
	if _routed:
		aim = _route_aim(here, speed)
		if absf(ahead.signed_angle_to(aim, Vector3.UP)) > 0.25:
			top = TURN_SPEED
	var ray_dir := aim.normalized() if _routed else ahead
	var query := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.4 + ray_dir * 2.6,
			here + Vector3.UP * 0.4 + ray_dir * (6.0 + speed), 0xFFFFFFFF, [_car.get_rid()])
	var hit := not _car.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if hit and _routed and _lane_shift < 1.0:
		_lane_shift = LANE_SHIFT
	_stuck = _stuck + delta if speed < 1.0 else 0.0
	if _stuck > 2.5:
		_stuck = 0.0
		if _routed:
			_lane_shift = LANE_SHIFT if _lane_shift < 1.0 else 0.0
		else:
			_lane = 3.25 if _lane > 5.0 else 6.75
	var angle := ahead.signed_angle_to(aim, Vector3.UP)
	var throttle := minf(CREEP, 0.0 if speed > 1.0 else clampf((top - speed) * 0.4, 0.0, 1.0)) if hit else clampf((top - speed) * 0.4, 0.0, 1.0)
	_car.set_input_override(throttle, (hit or (_routed and top < speed - 1.0)) and speed > 1.0, clampf(angle * 2.5, -1.0, 1.0))


func _measure(leg: String) -> void:
	var times := PackedFloat32Array()
	var sums := {"gpu": 0.0, "render": 0.0, "draws": 0.0}
	var tops := {"draws": 0, "cuerpos": 0}
	var hitches: PackedStringArray = []
	var view := root.get_viewport_rid()
	var from := _car.global_position.z
	_end.reset()
	var steps := 0
	var calm := Vector2.ZERO
	if _profile: EngineDebugger.profiler_enable(&"scripts", true, [96])
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < _seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		times.append(ms)
		# Cuadros sin paso de física: su media dice cuánto pesa la GPU sola.
		if _end.pasos == steps: calm += Vector2(ms, 1.0)
		steps = _end.pasos
		var gpu := _sample_view(view, times.size(), sums, tops)
		if ms > GOALS.tiron:
			hitches.append("%.1fms(t%.1f z%.0f gpu%.1f)" % [ms, (now - start) / 1e6, _car.global_position.z, gpu])
		_steer(LEGS[leg][2], ms / 1000.0)
	if _profile: EngineDebugger.profiler_enable(&"scripts", false)
	print("  sin física: %d cuadros a %.2f ms" % [calm.y, calm.x / maxf(calm.y, 1.0)])
	_report(leg, times, sums, tops, hitches, from)
	if _photo != "": root.get_texture().get_image().save_png("%s_%s.png" % [_photo, leg])


## Acumula las métricas de render y cuerpos visibles de un cuadro.
func _sample_view(view: RID, count: int, sums: Dictionary, tops: Dictionary) -> float:
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(view)
	sums.gpu += gpu
	sums.render += RenderingServer.viewport_get_measured_render_time_cpu(view)
	var draws := _draws()
	sums.draws += draws
	tops.draws = maxi(tops.draws, draws)
	tops.cuerpos = maxi(tops.cuerpos, _bodies() if count % 30 == 0 else 0)
	return gpu


## Misma cuenta que corridor_sim_checks.gd: con Jolt el monitor del motor da siempre 0.
func _bodies() -> int:
	var total := 0
	for body: Variant in _all_bodies:
		if not is_instance_valid(body) or not body.is_inside_tree(): continue
		var still: bool = body is RigidBody3D and (body.sleeping
			or body.freeze and not body.is_in_group(&"vehicles"))
		total += int(body.can_process() and not still)
	return total


func _on_added(node: Node) -> void:
	if (node is RigidBody3D or node is CharacterBody3D) and not _all_bodies.has(node): _all_bodies.append(node)


func _draws() -> int:
	return root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) \
		+ root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _report(leg: String, times: PackedFloat32Array, sums: Dictionary, tops: Dictionary,
		hitches: PackedStringArray, from: float) -> void:
	var total := 0.0
	for ms in times: total += ms
	times.sort()
	var count := times.size()
	var mean := total / count
	var p99 := times[int(count * 0.99)]
	var good: bool = mean <= GOALS.media and p99 <= GOALS.p99 and hitches.is_empty() \
		and tops.draws <= GOALS.draws and tops.cuerpos <= GOALS.cuerpos
	_failed = _failed or not good
	print("TRAMO %-13s %s media %.2f p50 %.2f p99 %.2f max %.1f >16.6: %d | GPU %.2f render %.2f proceso %.2f fisica %.2f+%.2f por paso | draws %.0f/%d cuerpos %d | %d cuadros, %.0f m" % [
		leg, "OK   " if good else "FALLO", mean, times[count / 2], p99, times[count - 1], hitches.size(),
		sums.gpu / count, sums.render / count, _end.suma_proceso / count, _end.suma_fisica / _end.pasos, _end.suma_motor / _end.pasos,
		sums.draws / count, tops.draws, tops.cuerpos, count, absf(_car.global_position.z - from)])
	if not hitches.is_empty(): print("  TIRONES ", " ".join(hitches.slice(0, 12)))
