extends Node
## Hito 6: coches de la fábrica en el agua del puerto. Comprueba que flotan pese lo que
## pesen, que el motor inundado se queda sin potencia hasta repararlo, que hundirse saca
## al conductor y que la lámina dibujada usa las mismas olas que la física.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const LANE_Z := 60.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _stage: Stage = null
var _harbor: Node3D = null
var _sunk: Array = []
var _signals: Node = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H6W] Olas, flotación en cuatro puntos y motor inundado")
	var failures := H6WaterPhysicsChecks.run_all()
	_check.call(failures.is_empty(), "solvers de olas, flotación y motor %s" % [failures])
	_harbor = _tree.get_first_node_in_group(&"harbor_water") as Node3D
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	await _surface()
	await _float()
	await _flood()
	await _leave_early()
	await _sink()
	_stage.clear()
	freeze.thaw()
	await _tree.physics_frame
	_done = true


func _wait(frames: int) -> void:
	for i in frames:
		await _tree.physics_frame


func _car(x: float, y: float) -> VehicleBody3D:
	var car := _stage.spawn(Vector3(x, y, LANE_Z), 0.0)
	car.set_physics_process(false)
	car.set_meta(&"force_rigid", true)  # lejos del jugador: ni burbuja ni sim_director
	return car


func _body(car: Node) -> RefCounted:
	return car.get_node(^"VehicleExtras").body


func _surface() -> void:
	var surface := _harbor.get_node(^"WaterSurface") as MeshInstance3D
	var material := surface.mesh.surface_get_material(0) as ShaderMaterial
	var wave: Vector4 = material.get_shader_parameter(&"wave_1")
	var before: float = material.get_shader_parameter(&"wave_time")
	await _wait(10)
	var after: float = material.get_shader_parameter(&"wave_time")
	_check.call(is_equal_approx(wave.x, HarborWaveSolver.W1_AMP) and after > before,
		"la lámina usa las olas del solver y avanza (%.2f -> %.2f)" % [before, after])
	_check.call(is_equal_approx(material.get_shader_parameter(&"shore_x"),
		HarborWaveSolver.get_default_shore_x())
		and is_equal_approx(_harbor.water_surface_y(), HarborWaveSolver.SEA_LEVEL_Y),
		"solver y puerto comparten orilla y nivel del mar")


func _float() -> void:
	var light := _car(360.0, 0.4)
	var heavy := _car(375.0, 0.4)
	heavy.mass = 4200.0
	await _wait(150)
	for car: VehicleBody3D in [light, heavy]:
		var y := car.global_position.y
		_check.call(_harbor.is_in_water(car) and y > -1.0 and y < 0.7
			and car.global_basis.y.y > 0.85,
			"%d kg flotan derechos a los 2,5 s (y %.2f)" % [int(car.mass), y])
	var tilt := light.global_basis.y.angle_to(Vector3.UP)
	_check.call(tilt > 0.001 and light.gravity_scale > 0.0,
		"el oleaje inclina el coche, sin apagar la gravedad (%.3f rad)" % tilt)


func _flood() -> void:
	var car := _car(395.0, -1.2)
	car.freeze = true
	var stock: float = car.engine_factor
	await _wait(120)
	_check.call(stock > 0.0 and is_zero_approx(car.engine_factor),
		"la toma de aire bajo el agua inunda el motor (%.2f -> %.2f)"
		% [stock, car.engine_factor])
	car.global_position = Vector3(250.0, 30.0, LANE_Z)
	await _wait(3)
	_body(car).hit(car, car.global_basis * Vector3(0.0, 0.0, 14.0))
	_check.call(not _harbor.is_in_water(car) and is_zero_approx(car.engine_factor),
		"fuera del agua y con otro golpe, el motor inundado sigue muerto")
	_body(car).repair(car)
	_check.call(is_equal_approx(car.engine_factor, stock), "el taller devuelve la potencia")


func _leave_early() -> void:
	var car := _car(410.0, -1.2)
	car.freeze = true
	var stock: float = car.engine_factor
	await _wait(25)
	var wet: float = car.engine_factor
	car.global_position = Vector3(250.0, 30.0, LANE_Z)
	await _wait(3)
	_check.call(wet > 0.0 and wet < stock and is_equal_approx(car.engine_factor, stock)
		and _harbor.floating_time(car) <= 0.0,
		"salir a tiempo recupera la potencia (%.2f -> %.2f)" % [wet, car.engine_factor])


func _sink() -> void:
	var car := _car(425.0, 0.4)
	car.add_to_group(&"player_vehicle")
	_signals = _tree.root.get_node(^"GlobalSignals")
	_signals.connect(&"vehicle_sunk", _on_sunk)
	await _wait(228)
	var early := _sunk.size()
	await _wait(132)
	_check.call(early == 0 and _harbor.is_sunk(car) and _sunk == [car],
		"flota 4 s y al hundirse saca una vez al conductor (%d, %d)" % [early, _sunk.size()])
	_signals.disconnect(&"vehicle_sunk", _on_sunk)
	car.remove_from_group(&"player_vehicle")
	_sunk.clear()


func _on_sunk(vehicle) -> void:
	_sunk.append(vehicle)
