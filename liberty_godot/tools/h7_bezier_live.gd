extends Node
## Hito 7: la carrocería curva puesta en coches de la fábrica. Comprueba que
## sustituye a la caja, que se comparte entre coches iguales, que se abolla y
## repara por separado y que el repintado le llega.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const STEP := 1.0 / 60.0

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
	print("[H7B] Carrocerías curvas")
	var failures := H7BezierBodyChecks.run_all()
	_check.call(failures.is_empty(), "perfiles, normales y mallas Bézier %s" % [failures])
	_check.call(BezierCarBody.prewarm() == BezierBodyProfile.ARCHETYPE_COUNT,
		"los cinco arquetipos quedan precalentados")
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	var camera := _tree.root.get_camera_3d()
	var near := _stage.place(Camera3D.new(), Vector3(36.0, Stage.CAR_Y + 3.0, 15.0)) as Camera3D
	near.make_current()
	_bodies()
	if is_instance_valid(camera):
		camera.make_current()
	_stage.clear()
	freeze.thaw()
	await _tree.physics_frame
	_done = true


func _bodies() -> void:
	var car := _car(30.0)
	var twin := _car(42.0)
	var shell := car.get_node_or_null(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var other := twin.get_node_or_null(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var chassis := car.get_node(^"Chassis") as MeshInstance3D
	_check.call(shell != null and other != null and not chassis.visible \
		and chassis.mesh is BoxMesh, "el sedán lleva carrocería curva y guarda su caja oculta")
	if shell == null or other == null:
		return
	var original := shell.mesh
	_check.call(original == other.mesh, "dos sedanes comparten la misma malla")
	_crash(car)
	_check.call(shell.mesh != original and _moved(original, shell.mesh) > 0.02,
		"el choque frontal hunde la chapa curva (%.3f m)" % _moved(original, shell.mesh))
	_check.call(other.mesh == original, "el gemelo sigue intacto")
	car.get_node(^"VehicleHealth").repair()
	_check.call(shell.mesh == original, "reparar devuelve la malla original")
	var paint := StandardMaterial3D.new()
	BezierCarBody.tint(car, paint)
	_check.call(shell.get_surface_override_material(0) == paint \
		and other.get_surface_override_material(0) != paint,
		"repintar cambia la chapa curva solo de ese coche")


func _car(x: float) -> VehicleBody3D:
	var car := _stage.spawn(Vector3(x, Stage.CAR_Y, 0.0), 0.0)
	car.set_physics_process(false)
	return car


func _crash(car: VehicleBody3D) -> void:
	var extras: Node = car.get_node(^"VehicleExtras")
	extras.reset_impact()
	extras.sample_crash(car.global_basis * Vector3(0.0, 0.0, -28.0), STEP)
	extras.sample_crash(Vector3.ZERO, STEP)


## Mayor desplazamiento de un vértice de la chapa entre dos mallas.
func _moved(before: Mesh, after: Mesh) -> float:
	var from: PackedVector3Array = before.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var to: PackedVector3Array = after.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var most := 0.0
	for i in mini(from.size(), to.size()):
		most = maxf(most, from[i].distance_to(to[i]))
	return most
