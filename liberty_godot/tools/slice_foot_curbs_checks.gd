extends Node
## Física a pie y banquetas: el barril no catapulta al jugador, el salto
## conserva el sprint en aire y al caer, y el vehículo trepa una banqueta de
## 0.18 m sin saltar ni trabarse. Arena aislada lejos del distrito.

const ARENA_X := 900.0
const ARENA_Z := 900.0
const CURB_HEIGHT := 0.18
const CURB_FRONT := 898.0
const CURB_LENGTH := 20.0
const JUMP_VELOCITY := 5.0
const SPRINT_MIN := 8.5
const CURB_TOP_MIN_Y := 0.90
const MAX_CAR_RISE := 1.25
const SIDEWALK_TARGET_Z := 878.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _player = null
var _arena: Node3D = null
var _saved_transform := Transform3D.IDENTITY
var _saved_active := true
var _started := false
var _done := false


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func finished() -> bool:
	return _done


func _run() -> void:
	_player = _tree.get_first_node_in_group("player")
	if _player == null:
		_check.call(false, "hay un jugador para las pruebas de física a pie")
		_done = true
		return
	_saved_transform = _player.global_transform
	_saved_active = bool(_player.active)
	_build_arena()
	await _check_paused_floor()
	await _check_barrel_collision()
	await _check_jump_sprint()
	await _check_curb_climb()
	_restore_player()
	_release_keys()
	if _arena != null and is_instance_valid(_arena):
		_arena.queue_free()
	_done = true


func _build_arena() -> void:
	_arena = Node3D.new()
	_arena.name = "FootCurbArena"
	_tree.root.add_child(_arena)
	_add_box(Vector3(ARENA_X, -0.5, ARENA_Z), Vector3(120, 1, 120), "Ground")
	var curb := _add_box(Vector3(ARENA_X, CURB_HEIGHT * 0.5, CURB_FRONT - CURB_LENGTH * 0.5),
		Vector3(14, CURB_HEIGHT, CURB_LENGTH), "Sidewalk")
	curb.collision_layer = 1


func _add_box(pos: Vector3, size: Vector3, box_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	_arena.add_child(body)
	return body


func _place_player(pos: Vector3) -> void:
	if _player.is_dead():
		_player.revive()
	if bool(_player.call("is_in_cover")):
		_player.call("toggle_cover")
	var stance = _player.get("_stance")
	if stance != null and bool(stance.call("crouching")):
		_player.call("toggle_crouch")
	_player.set("swimming", false)
	_player.active = true
	_player.visible = true
	_player.set_collision_enabled(true)
	_player.global_transform = Transform3D(Basis.IDENTITY, pos)
	_player.velocity = Vector3.ZERO
	var foot = _player.get("_foot")
	if foot != null and foot.has_method("reset"):
		foot.call("reset")


func _restore_player() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_player.global_transform = _saved_transform
	_player.velocity = Vector3.ZERO
	_player.active = _saved_active
	var foot = _player.get("_foot")
	if foot != null and foot.has_method("reset"):
		foot.call("reset")


func _press(keycode: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _release_keys() -> void:
	_press(KEY_W, false)
	_press(KEY_SHIFT, false)
	_press(KEY_SPACE, false)


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await _tree.physics_frame


func _spawn_barrel(pos: Vector3) -> RigidBody3D:
	var barrel := RigidBody3D.new()
	barrel.name = "TestBarrel"
	barrel.set_script(load("res://scripts/world/explosive_prop.gd"))
	barrel.position = pos
	_arena.add_child(barrel)
	return barrel


## Suelo lejano que gira a 0,05 rad/s: al irse de golpe uno de los dos, el
## jugador no debe heredar su velocidad (65 m/s a 1,2 km de brazo).
func _stand_on_spinning_floor() -> RigidBody3D:
	var spinner := RigidBody3D.new()
	spinner.gravity_scale = 0.0
	spinner.position = Vector3(0.0, 300.0, 0.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 1.0, 4.0)
	collision.shape = shape
	spinner.add_child(collision)
	_arena.add_child(spinner)
	spinner.angular_velocity = Vector3(-0.036, 0.0, 0.036)
	_place_player(spinner.position + Vector3.UP * 1.45)
	await _wait_physics(10)
	return spinner


func _check_paused_floor() -> void:
	var spinner := await _stand_on_spinning_floor()
	_player.active = false
	spinner.position = Vector3(ARENA_X, 300.0, ARENA_Z)
	await _wait_physics(2)
	_player.active = true
	await _wait_physics(3)
	_check.call(_player.velocity.length() < JUMP_VELOCITY,
		"tras una pausa el jugador no hereda la velocidad del suelo que se fue (%.2f m/s)" % _player.velocity.length())
	spinner.queue_free()


func _check_barrel_collision() -> void:
	# Con el salto desde un suelo que gira, el fallo del barril deja de ser azar.
	await _stand_on_spinning_floor()
	_place_player(Vector3(ARENA_X, 0.95, ARENA_Z + 4.0))
	var barrel := _spawn_barrel(Vector3(ARENA_X, 0.55, ARENA_Z + 1.0))
	await _wait_physics(20)
	_press(KEY_W, true)
	_press(KEY_SHIFT, true)
	var max_vy := -100.0
	var collided := false
	for _i in 70:
		await _tree.physics_frame
		max_vy = maxf(max_vy, float(_player.velocity.y))
		for s in _player.get_slide_collision_count():
			if _player.get_slide_collision(s).get_collider() == barrel:
				collided = true
	_release_keys()
	_check.call(collided, "el jugador corriendo choca contra el barril")
	_check.call(max_vy <= JUMP_VELOCITY + 0.01,
		"el barril no catapulta al jugador (velocity.y %.2f <= %.1f)" % [max_vy, JUMP_VELOCITY])
	barrel.queue_free()
	await _wait_physics(4)


func _check_jump_sprint() -> void:
	_place_player(Vector3(ARENA_X, 0.95, ARENA_Z + 2.0))
	await _wait_physics(6)
	_press(KEY_W, true)
	_press(KEY_SHIFT, true)
	await _wait_sprint()
	_press(KEY_SPACE, true)
	var jumped: Array = await _measure_jump()
	_release_keys()
	var saw_air: bool = bool(jumped[0])
	var min_air: float = float(jumped[1])
	var air_sprint_ok: bool = bool(jumped[2])
	var landed: bool = bool(jumped[3])
	var land_speed: float = float(jumped[4])
	var land_sprint: bool = bool(jumped[5])
	_check.call(saw_air and air_sprint_ok,
		"el salto corriendo conserva el estado de sprint en el aire")
	_check.call(saw_air and min_air >= SPRINT_MIN,
		"el salto conserva la velocidad horizontal de sprint en el aire (%.2f m/s)" % min_air)
	_check.call(landed and land_sprint,
		"al aterrizar con Shift se conserva el estado de sprint")
	_check.call(landed and land_speed >= SPRINT_MIN,
		"al aterrizar con Shift se conserva la velocidad de sprint (%.2f m/s)" % land_speed)
	await _wait_physics(4)


func _wait_sprint() -> void:
	for _i in 120:
		await _tree.physics_frame
		var flat := Vector2(_player.velocity.x, _player.velocity.z).length()
		if flat >= SPRINT_MIN + 0.3:
			return


func _measure_jump() -> Array:
	var saw_air := false
	var min_air := 999.0
	var air_sprint_ok := true
	var landed := false
	var land_speed := 0.0
	var land_sprint := false
	for i in 160:
		await _tree.physics_frame
		if i == 4:
			_press(KEY_SPACE, false)
		var on_floor: bool = _player.is_on_floor()
		if not on_floor and float(_player.global_position.y) > 1.2:
			saw_air = true
		if saw_air and not on_floor:
			var h: float = Vector2(_player.velocity.x, _player.velocity.z).length()
			min_air = minf(min_air, h)
			air_sprint_ok = air_sprint_ok and bool(_player.sprinting())
		elif saw_air and on_floor:
			landed = true
			land_speed = Vector2(_player.velocity.x, _player.velocity.z).length()
			land_sprint = bool(_player.sprinting())
			break
	return [saw_air, min_air, air_sprint_ok, landed, land_speed, land_sprint]


func _spawn_test_car():
	var factory = load("res://scripts/vehicle/traffic_factory.gd")
	var car = factory.create("sedan")
	car.set_meta(&"force_rigid", true)
	_arena.add_child(car)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(ARENA_X, 0.85, ARENA_Z + 0.6))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.controlled = false
	car._player_reference = _player
	car._state = "drive"
	car._braking = false
	return car


func _check_curb_climb() -> void:
	_place_player(Vector3(ARENA_X + 25.0, 0.95, ARENA_Z + 15.0))
	_player.active = false
	var car = _spawn_test_car()
	var target := Vector3(ARENA_X, 0.85, SIDEWALK_TARGET_Z)
	var max_y := -10.0
	var on_curb := false
	for _i in 200:
		await _tree.physics_frame
		if not is_instance_valid(car):
			break
		car._state = "drive"
		car._braking = false
		car._target_waypoint = target
		if _i % 20 == 0: print("TRZ ", _i, " ", car.global_position.z - ARENA_Z, " ", car.linear_velocity.length(), " x=", car.global_position.x - ARENA_X, " yaw=", car.global_rotation.y, " st=", car.steering, " ", car._target_waypoint)
		max_y = maxf(max_y, float(car.global_position.y))
		if car.global_position.z < CURB_FRONT - 1.0 \
				and float(car.global_position.y) > CURB_TOP_MIN_Y:
			on_curb = true
	var fwd: float = car.linear_velocity.dot(-car.global_transform.basis.z)
	var moved: bool = car.global_position.z < CURB_FRONT - 2.0 \
		and fwd > 0.5 and float(car.global_position.y) > CURB_TOP_MIN_Y
	_check.call(on_curb, "el vehículo sube la banqueta de 0.18 m")
	_check.call(moved, "el vehículo avanza sobre la banqueta sin trabarse (z=%.2f, v=%.2f)" % [car.global_position.z - ARENA_Z, fwd])
	_check.call(max_y <= MAX_CAR_RISE,
		"el vehículo trepa la banqueta sin saltar (max_y %.2f <= %.2f)" % [max_y, MAX_CAR_RISE])
	if is_instance_valid(car):
		car.queue_free()
	await _wait_physics(4)
