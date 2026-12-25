extends Node
## Hito 6: choques reales sobre coches de la fábrica y el sedán propio. Comprueba qué
## zona se daña, qué le hace a la conducción y a la chapa, y que reparar lo deshace.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const TrafficRespawn := preload("res://scripts/traffic/traffic_respawn.gd")
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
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
	print("[H6D] Daño por zonas, cristales y chapa abollada")
	var failures := H6DeformationChecks.run_all()
	_check.call(failures.is_empty(), "solvers de zonas, cristales y chapa %s" % [failures])
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	_stage = Stage.new(_tree)
	var camera := _tree.root.get_camera_3d()
	var near := _stage.place(Camera3D.new(), Vector3(36.0, Stage.CAR_Y + 3.0, 15.0)) as Camera3D
	near.make_current()
	_frontal()
	_side_pull()
	_landing()
	_own_sedan()
	_respawn()
	_far_away(near)
	if is_instance_valid(camera):
		camera.make_current()
	_stage.clear()
	freeze.thaw()
	await _tree.physics_frame
	_done = true


## Choque leído como en la partida: dos muestras seguidas de velocidad. `before` y
## `after` van en ejes del coche, que apunta a cualquier lado.
func _crash(car: VehicleBody3D, before: Vector3, after: Vector3) -> void:
	var extras: Node = car.get_node(^"VehicleExtras")
	extras.reset_impact()
	extras.sample_crash(car.global_basis * before, STEP)
	extras.sample_crash(car.global_basis * after, STEP)


func _car(x: float, yaw: float) -> VehicleBody3D:
	var car := _stage.spawn(Vector3(x, Stage.CAR_Y, 0.0), yaw)
	car.set_physics_process(false)
	return car


func _frontal() -> void:
	var car := _car(0.0, 0.9)
	var twin := _car(12.0, 0.0)
	var shell: MeshInstance3D = car.get_node(^"BodyShell")
	var original := shell.mesh
	var engine: float = car.engine_factor
	var paint := StandardMaterial3D.new()
	shell.set_surface_override_material(0, paint)
	_crash(car, Vector3(0.0, 0.0, -28.0), Vector3.ZERO)
	var body: RefCounted = car.get_node(^"VehicleExtras").body
	var nose: float = body.zones[VehicleZoneDamage.Zone.HOOD_ENGINE]
	_check.call(nose > 0.3 and is_zero_approx(body.zones[VehicleZoneDamage.Zone.TRUNK]),
		"el choque frontal daña el morro y no el maletero (%.2f)" % nose)
	_check.call(car.engine_factor < engine * 0.95, "con el motor tocado se pierde potencia")
	_check.call(body.glass[VehicleGlassState.Pane.WINDSHIELD] > VehicleGlassState.CRACK_THRESHOLD,
		"un frontal a 100 km/h raja el parabrisas")
	var depth := _front_depth(shell.mesh) - _front_depth(original)
	_check.call(depth > 0.03, "el morro queda hundido (%.3f m)" % depth)
	_check.call(shell.get_surface_override_material(0) == paint, "la chapa abollada conserva la pintura")
	_check.call((twin.get_node(^"BodyShell") as MeshInstance3D).mesh == original,
		"el gemelo sigue con la malla compartida intacta")
	var health: Node = car.get_node(^"VehicleHealth")
	health.repair()
	_check.call(shell.mesh == original and is_equal_approx(car.engine_factor, engine)
		and is_zero_approx(body.zones[VehicleZoneDamage.Zone.HOOD_ENGINE])
		and is_zero_approx(body.glass[VehicleGlassState.Pane.WINDSHIELD]),
		"reparar devuelve chapa, potencia, zonas y lunas")


## Z media de los vértices del morro: crece cuando la chapa entra hacia la cabina.
func _front_depth(mesh: Mesh) -> float:
	var edge := mesh.get_aabb().position.z + 0.35
	var total := 0.0
	var count := 0
	for surface in mesh.get_surface_count():
		for vertex: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if vertex.z < edge:
				total += vertex.z
				count += 1
	return total / maxi(count, 1)


## steer_bias() es positivo hacia la izquierda.
func _side_pull() -> void:
	var left := _car(24.0, 2.0)
	var right := _car(36.0, -1.0)
	_crash(left, Vector3(-20.0, 0.0, 0.0), Vector3.ZERO)
	_crash(right, Vector3(20.0, 0.0, 0.0), Vector3.ZERO)
	var left_bias: float = left.get_node(^"VehicleExtras").steer_bias()
	var right_bias: float = right.get_node(^"VehicleExtras").steer_bias()
	_check.call(absf(left_bias) > 0.02 and is_equal_approx(left_bias, -right_bias),
		"un golpe lateral tuerce la dirección y el contrario al revés (%.2f)" % left_bias)
	var glass: PackedFloat32Array = left.get_node(^"VehicleExtras").body.glass
	_check.call(VehicleGlassState.count_shattered(glass) == 1,
		"y revienta solo la ventanilla de ese lado %s" % [glass])


func _landing() -> void:
	var car := _car(48.0, 0.0)
	var original := (car.get_node(^"BodyShell") as MeshInstance3D).mesh
	_crash(car, Vector3(0.0, -14.0, 0.0), Vector3.ZERO)
	var body: RefCounted = car.get_node(^"VehicleExtras").body
	_check.call((car.get_node(^"BodyShell") as MeshInstance3D).mesh == original
		and VehicleZoneDamage.compute_mechanical_penalties(body.zones)["overall_integrity"] > 0.99,
		"caer de un salto no abolla la carrocería")


func _own_sedan() -> void:
	var car: VehicleBody3D = _stage.place(load(OWN_SCENE).instantiate(), Vector3(60.0, Stage.CAR_Y, 0.0))
	var chassis: MeshInstance3D = car.get_node(^"Chassis")
	var original := chassis.mesh
	_crash(car, Vector3(0.0, 0.0, 20.0), Vector3.ZERO)
	_check.call(chassis.mesh is ArrayMesh and chassis.mesh.surface_get_material(0)
		== original.surface_get_material(0), "el sedán propio también se abolla y guarda su color")
	car.get_node(^"VehicleHealth").repair()
	_check.call(chassis.mesh == original, "y el taller le devuelve el chasis de fábrica")


func _respawn() -> void:
	var car := _car(72.0, 0.0)
	var shell: MeshInstance3D = car.get_node(^"BodyShell")
	var original := shell.mesh
	_crash(car, Vector3(0.0, 0.0, -20.0), Vector3.ZERO)
	var dented := shell.mesh != original
	TrafficRespawn._place_vehicle(car, Vector4(72.0, Stage.CAR_Y, 20.0, 0.0))
	_check.call(dented and shell.mesh == original, "el tráfico reciclado reaparece sin abolladuras")


func _far_away(camera: Camera3D) -> void:
	var car := _car(84.0, 0.0)
	var shell: MeshInstance3D = car.get_node(^"BodyShell")
	var original := shell.mesh
	camera.global_position.x = -60.0
	_crash(car, Vector3(0.0, 0.0, -20.0), Vector3.ZERO)
	var body: RefCounted = car.get_node(^"VehicleExtras").body
	_check.call(shell.mesh == original and body.zones[VehicleZoneDamage.Zone.HOOD_ENGINE] > 0.1,
		"lejos de la cámara hay avería pero no se rehace la malla")
