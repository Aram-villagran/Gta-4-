extends Node
## Ciclo de vida del streaming: cinco vueltas de punta a punta sin fugas, puertas
## exteriores que viven con su manzana y un director de simulación que no despierta
## ni daña lo que otro sistema apagó. Ver docs/architecture_stability_audit.md.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const Niveles := preload("res://scripts/world/sim_levels.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const ACCESS_PATH := "res://scripts/vehicle/vehicle_access.gd"
const LAPS := 5
const TICK := 1.0 / 60.0
## Fuera del mapa: ni el director ni la burbuja gestionan estos coches.
const YARD := Vector3(760.0, 1.0, 700.0)
## Extremos del recorrido, a más de un anillo lejano (8 manzanas) uno del otro.
const ENDS: Array[Vector2i] = [Vector2i(-6, -6), Vector2i(9, 2)]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _traffic := TrafficFreeze.new()
var _access: GDScript = null
var _player: Node3D = null
var _director: Node = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started:
		return
	_started = true
	_access = load(ACCESS_PATH)
	_director = _district.get_node("SimDirector")
	_player = _tree.get_first_node_in_group("player")
	_traffic.freeze(_tree)
	_check_hostage()
	await _check_dormant_cars()
	await _check_laps()
	_traffic.thaw()
	_done = true


func _car(at: Vector3) -> VehicleBody3D:
	var car: VehicleBody3D = load(FACTORY_PATH).create("sedan")
	_district.add_child(car)
	car.global_position = at
	return car


## Cambiar de nivel no puede devolver la física al peatón que hace de escudo.
func _check_hostage() -> void:
	var shield := _player.get_node("HumanShield")
	_tree.get_first_node_in_group("pedestrians").global_position = _player.global_position + Vector3.RIGHT
	var held: bool = shield.grab()
	var ped = shield.held_ped()
	if held:
		# El peor caso: venía de un nivel lejano, con la física apagada por el director.
		var est: Dictionary = _director._estado(ped.get_instance_id(), "pedestrians")
		est["nivel"] = Niveles.OUT
		est["fisica"] = true
		_director.refresh_now()
	_check.call(held and not ped.is_physics_processing(),
		"ciclo de vida: el director no despierta al rehén")
	shield.release(false)


func _check_dormant_cars() -> void:
	var car := _car(YARD)
	var extras := car.get_node("VehicleExtras")
	var health := car.get_node("VehicleHealth")
	_director.force_level(car, Niveles.INTERVAL)
	_director._estados[car.get_instance_id()]["edge"]["speed"] = 16.0
	extras._physics_process(TICK)
	_director.force_level(car, Niveles.FULL)
	extras._physics_process(TICK)
	_check.call(car.linear_velocity.length() > 15.0 and health.health >= health.max_health,
		"ciclo de vida: reanudar un coche a %.0f m/s no cuenta como choque" % car.linear_velocity.length())
	_director.force_level(car, Niveles.INTERVAL)
	health._make_scrap()
	var parked := _car(_far_street())
	parked.set_meta(_access.PARKED, parked.global_position)
	for _i in 2:
		await _tree.physics_frame
	_director.refresh_now()
	_check.call(not car.is_physics_processing(), "ciclo de vida: la chatarra no recupera su IA de tráfico")
	_check.call(parked.is_physics_processing() and _director.level_of(parked) == -1,
		"ciclo de vida: el coche aparcado por el jugador no se marcha solo")
	car.free()
	parked.free()


## Calle dentro del mapa y a más de 80 m del jugador (nivel sin script).
func _far_street() -> Vector3:
	var side := -1.0 if _player.global_position.x > 0.0 else 1.0
	return Vector3(_player.global_position.x + side * 120.0, 1.0, _player.global_position.z)


## Cada vuelta deja el mismo censo: ni nodos de más, ni huérfanos, ni puertas
## de manzanas descargadas en el grupo de interactuables.
func _check_laps() -> void:
	var stream := _district.get_node("CityStreaming")
	var previous := _tree.root.get_camera_3d()
	var camera := Camera3D.new()
	_district.add_child(camera)
	camera.make_current()
	# Sin director los coches apartados no cambian de manzana entre vuelta y vuelta.
	_director.set_process(false)
	var census: Array[Vector3i] = []
	for _lap in LAPS:
		for key in ENDS:
			_travel(stream, camera, key)
			await _tree.process_frame
			await _tree.process_frame
		census.append(Vector3i(_count(stream), _doors(stream).size(),
			int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))))
	_check.call(census.count(census[0]) == LAPS,
		"ciclo de vida: %d vueltas dejan los mismos nodos, puertas y huérfanos %s" % [LAPS, census[0]])
	_check_doors(stream)
	if is_instance_valid(previous):
		previous.make_current()
	camera.free()
	_director.set_process(true)
	stream._process(TICK)


func _travel(stream: Node, camera: Camera3D, key: Vector2i) -> void:
	camera.global_position = CityConfig.block_center(key.x, key.y) + Vector3.UP * 3.0
	stream._process(TICK)
	for _i in 5000:
		if stream.is_settled():
			return
		stream._process(TICK)


func _count(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += _count(child)
	return total


func _doors(stream: Node) -> Array[Node]:
	return _tree.get_nodes_in_group(&"interactables").filter(
		func(node: Node) -> bool: return stream.is_ancestor_of(node))


func _check_doors(stream: Node) -> void:
	var expected := 0
	for key in stream._chunks:
		expected += int(Economy.has_access(key.x, key.y))
	var doors := _doors(stream)
	var answering := 0
	var visitor := Node3D.new()
	_district.add_child(visitor)
	for door in doors:
		visitor.global_position = (door as Node3D).global_position + Vector3(0.0, 0.0, -1.5)
		answering += int(door.get_prompt(visitor) != "" and door.interact(visitor) != "")
	visitor.free()
	_check.call(expected > 0 and doors.size() == expected and answering == expected,
		"ciclo de vida: las %d puertas exteriores cargadas responden" % expected)
