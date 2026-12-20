extends SceneTree
## Un coche de tráfico robado frena a 126 km/h, en recto y girando, con S y con
## freno de mano, sin volcar ni levantar el eje trasero.
## Uso: godot --headless --fixed-fps 60 --path liberty_godot --script res://tools/player_brake_checks.gd

# load() y no preload(): la fábrica depende de autoloads que aún no existen al compilar.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const SEDAN_SCENE := "res://scenes/traffic/traffic_sedan.tscn"
const KINDS := ["scene", "sedan", "suv", "sports", "truck", "tow", "aston_gt", "ls400",
	"corolla", "hatch_econ", "suv_family", "van_cargo", "super_exotic"]
const MANEUVERS := {
	"S": [KEY_S], "S+A": [KEY_S, KEY_A],
	"mano": [KEY_SPACE], "mano+A": [KEY_SPACE, KEY_A],
}
const START_SPEED := 35.0
const MAX_STOP_SECONDS := 4.5

var _fails: Array[String] = []
var _done := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_add_ground()
	for kind in KINDS:
		for maneuver in MANEUVERS:
			await _brake(kind, maneuver)
	_expect(_done == KINDS.size() * MANEUVERS.size(), "todas las maniobras completadas")
	print("PLAYER_BRAKE_CHECKS: %s" % ("OK" if _fails.is_empty() else "FAIL %s" % [_fails]))
	quit(1 if not _fails.is_empty() else 0)


func _spawn(kind: String) -> VehicleBody3D:
	var car: VehicleBody3D = load(SEDAN_SCENE).instantiate() if kind == "scene" \
		else load(FACTORY).create(kind)
	root.add_child(car)
	car.global_position = Vector3(0, 1, 0)
	car.controlled = true
	await _wait(90)
	car.linear_velocity = Vector3(0, 0, -START_SPEED)
	# Sin conductor no hay control aéreo que enderece el coche y tape un vuelco.
	car.get_node("VehicleExtras")._driver = null
	await _wait(20)
	return car


func _brake(kind: String, maneuver: String) -> void:
	var car := await _spawn(kind)
	_press(MANEUVERS[maneuver], true)
	var rear_air := 0
	var min_up := 1.0
	var stop := -1.0
	var front_brake := 0.0
	for i in 300:
		await physics_frame
		rear_air += int(not car._rear_left.is_in_contact() and not car._rear_right.is_in_contact())
		min_up = minf(min_up, car.global_transform.basis.y.y)
		front_brake = maxf(front_brake, car._front_left.brake)
		if car.linear_velocity.length() < 0.7:
			stop = i / 60.0
			break
	_press(MANEUVERS[maneuver], false)
	var label := "%s %s" % [kind, maneuver]
	print("%-20s rear_air=%d min_up=%.2f stop=%.2f v_end=%.1f front_brake=%.0f" % [
		label, rear_air, min_up, stop, car.linear_velocity.length(), front_brake])
	_expect(min_up > 0.9, label + ": no vuelca")
	_expect(rear_air == 0, label + ": eje trasero en el suelo")
	if maneuver == "S":
		_expect(stop > 0.0 and stop < MAX_STOP_SECONDS, label + ": se detiene a tiempo")
	elif maneuver == "mano":
		_expect(front_brake == 0.0, label + ": freno de mano solo atrás")
	_done += 1
	car.queue_free()
	await _wait(2)


func _press(keys: Array, pressed: bool) -> void:
	for key in keys:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fails.append(label)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _add_ground() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	var collision := CollisionShape3D.new()
	collision.shape = box
	var ground := StaticBody3D.new()
	ground.position = Vector3(0, -1, 0)
	ground.add_child(collision)
	root.add_child(ground)
