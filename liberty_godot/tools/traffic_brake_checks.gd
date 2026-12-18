extends SceneTree
## T2 (Issue #30): un coche lanzado a 14 m/s hacia un cruce en rojo
## (estado stop_at_intersection) debe frenar de verdad antes de la línea.
## Uso: godot --headless --path liberty_godot --script res://tools/traffic_brake_checks.gd

const SEDAN_SCENE := "res://scenes/traffic/traffic_sedan.tscn"
const START_SPEED := 14.0
const LINE_Z := -30.0

var _car = null
var _fails: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_add_ground()
	_add_player()
	await _spawn()
	await _test_red_light_braking()
	_test_overspeed_brake()
	print("TRAFFIC_BRAKE_CHECKS: %s" % ("OK" if _fails.is_empty() else "FAIL %s" % [_fails]))
	quit(1 if not _fails.is_empty() else 0)


func _spawn() -> void:
	_car = load(SEDAN_SCENE).instantiate()
	_car.position = Vector3(0, 1, 0)
	root.add_child(_car)
	_car.set_meta(&"force_rigid", true)
	await _wait(10)


func _test_red_light_braking() -> void:
	_car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1, 0))
	_car.linear_velocity = Vector3(0, 0, -START_SPEED)
	_car.angular_velocity = Vector3.ZERO
	_car._state = "stop_at_intersection"
	_car._state_timer = 0.0
	_car._target_waypoint = Vector3(0, 1, -100)
	await physics_frame
	_expect(_car.engine_force == 0.0, "stop_at_intersection pone engine_force a 0")
	_expect(_car._sensor_center.enabled, "rayo central sigue encendido mientras frena a 14 m/s")
	var speed_before_line := START_SPEED
	var brake_seen := false
	var stopped := false
	for _i in 600:
		await physics_frame
		var fwd: float = _car.linear_velocity.dot(-_car.global_transform.basis.z)
		if _car._front_left.brake > 0.0:
			brake_seen = true
		if _car.global_position.z > LINE_Z:
			speed_before_line = fwd
		if absf(fwd) < 0.25:
			stopped = true
			break
		if _car.global_position.z <= LINE_Z and _i > 30:
			break
	print("brake_checks: speed_before_line=%.2f stopped=%s z=%.2f" % [speed_before_line, stopped, _car.global_position.z])
	_expect(brake_seen, "stop_at_intersection aplica max_brake_force")
	_expect(speed_before_line < START_SPEED * 0.5, "velocidad antes de la línea < 50% de 14 m/s")
	_expect(stopped, "el coche se detiene realmente (forward_speed < 0.25)")
	_car._sync_sensor()
	_expect(not _car._sensor_center.enabled, "rayo central se apaga solo ya detenido")


func _test_overspeed_brake() -> void:
	_car._state = "drive"
	_car._braking = false
	_car._drive_normal(START_SPEED + 6.0, 0.016)
	_expect(_car._front_left.brake > 0.0, "_drive_normal frena si supera ai_target_speed con margen")
	print("brake_checks: overspeed_front_brake=%.1f" % _car._front_left.brake)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fails.append(label)
		printerr("FAIL: " + label)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _add_player() -> void:
	var player := Node3D.new()
	player.position = Vector3(0, 1, 0)
	player.add_to_group("player")
	root.add_child(player)


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	ground.position = Vector3(0, -0.5, 0)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4000, 1, 4000)
	mesh.mesh = box
	ground.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	collision.shape = shape
	ground.add_child(collision)
	root.add_child(ground)
