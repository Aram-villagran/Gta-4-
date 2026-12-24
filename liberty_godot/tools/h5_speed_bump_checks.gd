extends Node
## Hito 5, topes: sitio de cada uno en la ciudad viva y paso de coches, tráfico con IA y
## jugador a pie sobre la forma del tope real, copiada a una arena lejos del distrito.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const ARENA := Vector3(900.0, 0.0, 900.0)
const START_Z := 14.0
const MIN_TO_CROSSING := 15.0
const NAMES: Array[StringName] = [&"centro", &"residencial"]
## Meseta, dos rampas y dos costados del tope.
const PROBES: Array[Vector3] = [Vector3.ZERO, Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
	Vector3(6.3, 0.0, 0.0), Vector3(-6.3, 0.0, 0.0)]

var _tree: SceneTree
var _district: Node
var _check: Callable
var _done := false
var _started := false
var _player: CharacterBody3D
var _bumps: StaticBody3D
var _arena := Node3D.new()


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
	_player = _tree.get_first_node_in_group("player")
	_bumps = _district.get_node_or_null("CityStreaming/SpeedBumps")
	_check.call(_bumps != null, "hito 5: la ciudad viva tiene topes")
	if _bumps != null and _player != null:
		await _check_sites()
		var home := _player.global_transform
		var active: bool = _player.active
		_build_arena()
		await _check_rides()
		await _check_traffic()
		await _check_walk()
		_arena.free()
		_player.global_transform = home
		_player.velocity = Vector3.ZERO
		_player.active = active
	_done = true


func _check_sites() -> void:
	var traffic := TrafficFreeze.new()
	traffic.freeze(_tree)
	await _wait(2)
	var space := _bumps.get_world_3d().direct_space_state
	var zones := {}
	var placed := true
	var smooth := true
	var shapes := _bumps.find_children("*", "CollisionShape3D", false, false)
	for shape: CollisionShape3D in shapes:
		var site := shape.global_position
		zones[CityConfig.neighborhood_at(site)] = true
		placed = placed and CityConfig.on_street(site) and site.x != 0.0 \
			and site.distance_to(CityConfig.nearest_crossing(site)) >= MIN_TO_CROSSING \
			and not _touches_core(site)
		for probe in PROBES:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				site + probe + Vector3.UP * 0.5, site + probe + Vector3.DOWN * 0.5, 1))
			smooth = smooth and hit.get("collider") == _bumps and hit["normal"].y > 0.97
	traffic.thaw()
	_check.call(placed and shapes.size() > 40,
		"hito 5: %d topes a mitad de cuadra, sobre la calzada y fuera del núcleo" % shapes.size())
	_check.call(zones.has_all(NAMES) and zones.size() == NAMES.size(),
		"hito 5: solo hay topes en calles residenciales y comerciales del centro")
	_check.call(smooth, "hito 5: cada tope tiene colisión real y ninguna cara vertical")


func _touches_core(site: Vector3) -> bool:
	var west := CityConfig.chunk_at(site + Vector3.LEFT * CityConfig.STREET_WIDTH)
	var east := CityConfig.chunk_at(site + Vector3.RIGHT * CityConfig.STREET_WIDTH)
	return CityConfig.is_core(west.x, west.y) or CityConfig.is_core(east.x, east.y)


## Suelo liso y, en el origen de la arena, la misma forma que hay en la calle.
func _build_arena() -> void:
	_arena.position = ARENA
	_tree.root.add_child(_arena)
	var ground := BoxShape3D.new()
	ground.size = Vector3(80.0, 1.0, 160.0)
	for shape: Shape3D in [ground, _bumps.find_children("*", "CollisionShape3D", false, false)[0].shape]:
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		body.position.y = -0.5 if shape == ground else 0.0
		_arena.add_child(body)
	_place_player(Vector3(25.0, 0.95, 0.0), false)


func _place_player(local: Vector3, active: bool) -> void:
	_player.global_transform = Transform3D(Basis.IDENTITY, ARENA + local)
	_player.velocity = Vector3.ZERO
	_player.active = active


func _wait(frames: int) -> void:
	for i in frames:
		await _tree.physics_frame


func _spawn_car(controlled: bool) -> VehicleBody3D:
	var car: VehicleBody3D = load("res://scripts/vehicle/traffic_factory.gd").create("sedan")
	car.set_meta(&"force_rigid", true)
	_arena.add_child(car)
	car.position = Vector3(0.0, 0.85, START_Z)
	car.controlled = controlled
	car._player_reference = _player
	car._extras._driver = null  # sin conductor no hay control aéreo que tape un vuelco
	return car


## Pasa el tope sin tocar los pedales. "flat" y "rise" son lo que sube la carrocería
## antes y encima del tope, "up" su inclinación y "air" los ticks sin ninguna rueda.
func _ride(kmh: float) -> Dictionary:
	var car := _spawn_car(true)
	await _wait(60)
	var rest := car.position.y
	var out := {"flat": 0.0, "rise": 0.0, "up": 1.0, "air": 0, "keep": 0.0}
	car.linear_velocity = Vector3.FORWARD * kmh / 3.6
	car._extras.reset_impact()
	while car.position.z > -START_Z and out["air"] < 60 and car.linear_velocity.z < -1.0:
		await _tree.physics_frame
		var stage := "flat" if car.position.z > 5.0 else "rise"
		out[stage] = maxf(out[stage], car.position.y - rest)
		out["up"] = minf(out["up"], car.basis.y.y)
		out["air"] += int(not car._tires.any(func(tire: Node) -> bool: return tire.get_parent().is_in_contact()))
	out["keep"] = -car.linear_velocity.z * 3.6 / kmh
	car.queue_free()
	return out


func _check_rides() -> void:
	var slow: Dictionary = await _ride(30.0)
	_check.call(slow["rise"] > slow["flat"] + 0.03 and slow["rise"] < 0.15 and slow["up"] > 0.99 \
		and slow["air"] == 0 and slow["keep"] > 0.75,
		"hito 5: a 30 km/h el coche nota el tope y pasa estable (%s)" % [slow])
	var fast: Dictionary = await _ride(80.0)
	_check.call(fast["rise"] > slow["rise"] and fast["rise"] < 0.3 and fast["up"] > 0.98 \
		and fast["air"] <= 6 and fast["keep"] > 0.85,
		"hito 5: a 80 km/h el tope sacude más, pero no vuelca ni lanza el coche (%s)" % [fast])


## Un coche con IA arranca parado junto al tope y lo cruza. Tan cerca llega a menos de
## 7 m/s, que es cuando curb_assist actuaría si lo tomara por un bordillo.
func _check_traffic() -> void:
	var car := _spawn_car(false)
	car.position.z = 5.0
	var assist := 0.0
	for i in 420:
		await _tree.physics_frame
		car._target_waypoint = ARENA + Vector3(0.0, 0.0, -70.0)
		assist = maxf(assist, car._extras._curb._active_time)
		if car.position.z < -START_Z:
			break
	_check.call(car.position.z < -START_Z and car.linear_velocity.length() > 3.0,
		"hito 5: el tráfico con IA cruza el tope sin quedarse parado (z %.1f)" % car.position.z)
	_check.call(assist == 0.0, "hito 5: curb_assist no toma el tope por un bordillo")
	car.queue_free()


func _check_walk() -> void:
	_place_player(Vector3(0.0, 0.95, 3.0), true)
	await _wait(20)
	var floor_y := _player.global_position.y
	var top := 0.0
	_press(true)
	for i in 300:
		await _tree.physics_frame
		top = maxf(top, _player.global_position.y - floor_y)
		if _player.global_position.z < ARENA.z - 3.0:
			break
	_press(false)
	_check.call(_player.global_position.z < ARENA.z - 2.9 and top > 0.06 and top < 0.2,
		"hito 5: el jugador cruza el tope a pie sin atorarse (sube %.2f m)" % top)


func _press(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
