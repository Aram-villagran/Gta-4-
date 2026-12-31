extends Node
## Hito 7: pintura con laca en coches de la fábrica. Comprueba que el choque raya
## solo al coche golpeado, que reparar lo limpia, que el repintado usa el mismo
## shader y que la presa mide el agua con la ola de cada punto.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")
const VehiclePaint := preload("res://scripts/visual/vehicle_paint.gd")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const STEP := 1.0 / 60.0
const FRONT := &"u_zone_damage_front"
const DIRT := &"u_dirt_amount"

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _stage: Stage = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H7P] Pintura con laca, arañazos por zona y ola local")
	var failures := H7PbrShaderChecks.run_all()
	_check.call(failures.is_empty(), "shader, escama, suciedad y zonas %s" % [failures])
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	_paint()
	_waves()
	_stage.clear()
	freeze.thaw()
	await _tree.physics_frame
	_done = true


func _paint() -> void:
	var car := _car(30.0)
	var twin := _car(42.0)
	var shell := car.get_node(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var other := twin.get_node(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var body: RefCounted = car.get_node(^"VehicleExtras").body
	_crash(car)
	var hurt := _zones(shell)
	_check.call(hurt.y > 0.05, "el choque frontal raya el morro (%.2f)" % hurt.y)
	_check.call(_zones(other) == Vector3.ZERO, "el gemelo sigue sin arañazos")
	_check.call(not body.wear.apply_to_material([shell] as Array[GeometryInstance3D]),
		"sin cambios no se vuelve a escribir en el shader")
	for i in 40:
		body.step(car, 20.0, 0.25)
	car.get_node(^"VehicleHealth").repair()
	var dirt := float(shell.get_instance_shader_parameter(DIRT))
	_check.call(_zones(shell) == Vector3.ZERO
		and is_equal_approx(dirt, VehicleSurfaceWearController.WASH_CLEAN_DIRT),
		"reparar borra arañazos y suciedad (%.2f)" % dirt)
	VehiclePaint.repaint(car, VehiclePaint.PALETTE[1])
	var paint := shell.get_surface_override_material(0) as ShaderMaterial
	_check.call(paint != null and paint.shader == AutomotiveShader.shader()
		and paint != other.get_surface_override_material(0),
		"el repintado conserva la laca y no toca al gemelo")


## Un punto entre el valle y la cresta está dentro o fuera según la ola de su sitio.
func _waves() -> void:
	var harbor := _tree.get_first_node_in_group(&"harbor_water") as Node3D
	var probe := _stage.place(Node3D.new(), Vector3.ZERO) as Node3D
	var wrong := 0
	var crests := 0
	for i in 60:
		var x := -720.0 + i * 1.5
		var wave := HarborWaveSolver.sample_water_height(x, 4900.0, harbor._time, CorridorMap.EL_REJON)
		crests += int(wave > CorridorMap.WATER_LEVEL[CorridorMap.EL_REJON] + 0.05)
		probe.global_position = Vector3(x, wave - 0.02, 4900.0)
		wrong += int(not harbor.is_in_water(probe))
		probe.global_position.y = wave + 0.02
		wrong += int(harbor.is_in_water(probe))
	_check.call(wrong == 0 and crests > 0,
		"is_in_water sigue la ola en 60 puntos (%d en cresta, %d errores)" % [crests, wrong])


func _zones(node: GeometryInstance3D) -> Vector3:
	var value: Variant = node.get_instance_shader_parameter(FRONT)
	return value if value is Vector3 else Vector3.ZERO


func _car(x: float) -> VehicleBody3D:
	var car := _stage.spawn(Vector3(x, Stage.CAR_Y, 0.0), 0.0)
	car.set_physics_process(false)
	return car


func _crash(car: VehicleBody3D) -> void:
	var extras: Node = car.get_node(^"VehicleExtras")
	extras.reset_impact()
	extras.sample_crash(car.global_basis * Vector3(0.0, 0.0, -28.0), STEP)
	extras.sample_crash(Vector3.ZERO, STEP)
