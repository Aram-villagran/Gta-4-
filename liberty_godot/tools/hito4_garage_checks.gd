extends Node
## Cochera del piso franco con un coche de tráfico robado, a cuadros reales: guardarlo
## no rompe su física, el tráfico no se lo lleva y take() lo devuelve a la calle.

const CityConfig := preload("res://scripts/world/city_config.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const ACCESS_PATH := "res://scripts/vehicle/vehicle_access.gd"
const BUBBLE_PATH := "res://scripts/vehicle/physics_bubble.gd"
const SCHEDULER_PATH := "res://scripts/core/ai_scheduler.gd"
const KEEP: Array[StringName] = [&"global_transform", &"velocity", &"health", &"active",
	&"visible", &"collision_layer", &"collision_mask"]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _player: CharacterBody3D = null
var _safe: Node3D = null
var _access: GDScript = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if not _started:
		_started = true
		_run()


func _run() -> void:
	print("[H4G] Cochera del piso franco con un coche robado")
	_player = _tree.get_first_node_in_group(&"player") as CharacterBody3D
	_safe = _district.get_node(^"Slice7World/Safehouse")
	_access = load(ACCESS_PATH)
	var wanted := _tree.root.get_node(^"WantedManager")
	var stars: int = wanted.call("get_stars")
	var home := {}
	for property in KEEP:
		home[property] = _player.get(property)
	wanted.call("clear_wanted")
	var car := _stolen_car()
	await _check_store(car)
	await _check_take(car)
	await _check_second(car)
	for property in KEEP:
		_player.set(property, home[property])
	_safe.set("_stored_vehicle", null)
	wanted.call("set_stars", stars)
	_done = true


func _frames(count: int) -> void:
	for _i in count:
		await _tree.physics_frame


## Coche de tráfico que ya pasó por la burbuja de física, con el jugador al volante.
func _stolen_car() -> VehicleBody3D:
	var car: VehicleBody3D = load(FACTORY_PATH).create("sedan")
	_district.add_child(car)
	car.global_position = _safe.call("garage_exit_position") + Vector3.UP
	load(BUBBLE_PATH)._set_kinematic(car, true)
	_access.take(car)
	return car


func _sound(car: VehicleBody3D) -> bool:
	return car.global_position.is_finite() and car.get_children().all(
		func(node: Node) -> bool: return not (node is VehicleWheel3D) or node.transform.is_finite())


## Lo guarda y manda al jugador a la otra punta del núcleo, a más de 180 m.
func _check_store(car: VehicleBody3D) -> void:
	await _frames(30)
	_safe.call("enter", _player)
	await _frames(30)
	_check.call(_sound(car) and car.freeze, "hito 4c: guardar un coche robado no corrompe sus ruedas")
	_player.global_position = CityConfig.block_center(CityConfig.CORE_COL_MAX, CityConfig.CORE_ROW_MIN) \
		+ Vector3(16.0, 1.0, -16.0)
	await _frames(60)
	var spot: Vector3 = _safe.call("garage_position")
	var far := _player.global_position.distance_to(spot)
	_check.call(far > 180.0 and car.global_position.distance_to(spot) < 0.1 and _safe.call("stored_vehicle") == car,
		"hito 4c: el tráfico no se lleva el coche guardado (%.1f m, con el jugador a %.0f m)" \
		% [car.global_position.distance_to(spot), far])


func _check_take(car: VehicleBody3D) -> void:
	_player.global_position = _safe.call("door_position") + Vector3.UP
	_player.active = false
	_access.take(car)
	await _frames(30)
	var from := car.global_position
	_press_w(true)
	await _frames(90)
	_press_w(false)
	_check.call(_sound(car) and car.global_position.distance_to(from) > 1.0 and car.is_in_group(&"traffic"),
		"hito 4c: el coche guardado vuelve a rodar y al tráfico (%.1f m)" % car.global_position.distance_to(from))


## Solo cabe un coche: el segundo saca al primero, que vuelve a la calle.
func _check_second(first: VehicleBody3D) -> void:
	_safe.call("enter", _player)
	_district.move_child(first, 0)  # delante del tráfico vivo: ver _check_freed()
	var second := _stolen_car()
	_safe.call("enter", _player)
	await _frames(30)
	_check.call(_safe.call("stored_vehicle") == second and second.freeze and _sound(second) and _sound(first) \
		and not first.freeze and first.is_in_group(&"traffic") and first.has_meta(_access.PARKED) \
		and first.global_position.distance_to(_safe.call("garage_exit_position")) < 3.0,
		"hito 4c: guardar un segundo coche deja el primero aparcado a la puerta")
	_check_freed(first)
	second.free()


## Liberar un coche con la lista del cuadro ya cacheada no corta el tick de la flota.
func _check_freed(car: VehicleBody3D) -> void:
	var fleet := _tree.get_first_node_in_group(&"traffic_fleet")
	var cached: Array = load(SCHEDULER_PATH).nodes(&"traffic")
	var listed := cached.has(car)
	car.free()
	fleet.call("tick")
	var alive := cached.filter(func(node: Variant) -> bool: return is_instance_valid(node))
	var slots: Dictionary = fleet.get("_slot_by_id")
	_check.call(listed and not alive.is_empty() and alive.all(
		func(node: Node) -> bool: return slots.has(node.get_instance_id())),
		"hito 4c: liberar un coche a mitad de cuadro no corta la flota (%d de %d)" % [slots.size(), alive.size()])


func _press_w(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
