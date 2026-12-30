extends Node
## Hito 7: atmósfera, espuma del puerto y luces policiales ya conectadas al juego.
## Comprueba que el reloj del solver y el del ciclo encienden a la vez, que la hora
## dorada calienta el sol, que la lámina lleva espuma y que la torreta alterna y se
## apaga a más de 45 m de la cámara.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const ROADBLOCK_PATH := "res://scripts/police/roadblock.gd"
const FOAM_SHADER := "res://shaders/world/liberty_harbor_foam.gdshader"
const STEP := 1.0 / 60.0
const OutIdx := MexicanAtmosphereSolver.OutIdx

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _stage: Stage = null
var _cycle: Node = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H7A] Atmósfera, espuma del puerto y luces policiales")
	var failures := H7AtmosphereFoamChecks.run_all()
	_check.call(failures.is_empty(), "solvers de atmósfera, espuma y luces %s" % [failures])
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	_cycle = _tree.root.get_node("DayNight")
	_clock()
	_golden_hour()
	_foam()
	await _roadblock()
	_stage.clear()
	freeze.thaw()
	await _tree.physics_frame
	_done = true


## Los faros del solver y is_night() no pueden discrepar en ningún segundo del ciclo.
func _clock() -> void:
	var buf := MexicanAtmosphereSolver.create_output_buffer()
	var wrong := 0
	for second in int(_cycle.DAY_LENGTH):
		var t := second + 0.5
		MexicanAtmosphereSolver.evaluate_atmosphere(buf, _cycle.hour_at(t))
		wrong += int((buf[OutIdx.HEADLIGHTS_ON] > 0.5) != (_cycle._sun_factor(t) <= 0.5))
	_check.call(wrong == 0, "faros del solver y noche del ciclo coinciden (%d s mal)" % wrong)


func _golden_hour() -> void:
	var sun := _tree.get_first_node_in_group(&"sun") as DirectionalLight3D
	var saved: float = _cycle.time_of_day
	_cycle.set_time(60.0)
	var noon := sun.light_color
	_cycle.set_time(225.0)
	var golden := sun.light_color
	var energy := sun.light_energy
	_cycle.set_time(saved)
	_check.call(golden.r - golden.b > noon.r - noon.b + 0.2 and energy > 0.5,
		"la hora dorada calienta el sol sin apagarlo (R-B %.2f -> %.2f, energía %.2f)"
		% [noon.r - noon.b, golden.r - golden.b, energy])


func _foam() -> void:
	var harbor := _tree.get_first_node_in_group(&"harbor_water")
	var surface := harbor.get_node(^"WaterSurface") as MeshInstance3D
	var material := surface.mesh.surface_get_material(0) as ShaderMaterial
	_check.call(material.shader.resource_path == FOAM_SHADER
		and is_equal_approx(material.get_shader_parameter(&"u_wave_amp"), surface.CREST_M)
		and float(material.get_shader_parameter(&"u_foam_boost")) > 1.0,
		"la lámina del puerto lleva espuma medida con la cresta real (%.3f m)" % surface.CREST_M)


func _roadblock() -> void:
	var block := _stage.place(load(ROADBLOCK_PATH).new(), Vector3(80.0, Stage.CAR_Y, 0.0))
	block.finish_now()
	var cruiser := block.get_node(^"CruiserLeft") as VehicleBody3D
	var shell := cruiser.get_node(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var paint := shell.get_surface_override_material(0) as ShaderMaterial
	_check.call(paint != null and paint.shader == AutomotiveShader.shader()
		and is_equal_approx(paint.get_shader_parameter("u_metallic"), 0.38),
		"la patrulla lleva la laca policial")
	var lights := cruiser.get_node(^"VehicleLights")
	lights.set_process(false)
	var camera := Camera3D.new()
	_stage.place(camera, cruiser.global_position + Vector3(0.0, 2.0, 10.0))
	var previous := _tree.root.get_viewport().get_camera_3d()
	camera.make_current()
	var near := _flashes(lights)
	camera.global_position.z += 40.0
	var far := _flashes(lights)
	if is_instance_valid(previous):
		previous.make_current()
	_check.call(near.x > 5 and near.y > 5 and near.z == 0,
		"la torreta alterna rojo y azul sin solaparse %s" % near)
	_check.call(far == Vector3i.ZERO, "a 50 m de la cámara la torreta no gasta luces %s" % far)
	await _tree.physics_frame


## Cuadros con rojo, con azul y con los dos a la vez durante un segundo.
func _flashes(lights: Node) -> Vector3i:
	var seen := Vector3i.ZERO
	for i in 60:
		lights._process(STEP)
		var red: bool = lights._bar_red.visible
		var blue: bool = lights._bar_blue.visible
		seen += Vector3i(int(red), int(blue), int(red and blue))
	return seen
