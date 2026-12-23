extends SceneTree
## El sedán propio y cada coche de tráfico robado frenan a 126 km/h, en recto y girando, con S y con
## freno de mano, sin volcar, levantar el eje trasero ni hacer un trompo. Con freno de mano y giro cada
## clase deriva en su rango, y al soltarlo se endereza.
## Uso: godot --headless --fixed-fps 60 --path liberty_godot --script res://tools/player_brake_checks.gd

# load() y no preload(): la fábrica depende de autoloads que aún no existen al compilar.
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
const SEDAN_SCENE := "res://scenes/traffic/traffic_sedan.tscn"
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
const KINDS := ["own", "scene", "sedan", "suv", "sports", "truck", "tow", "aston_gt", "ls400",
	"corolla", "hatch_econ", "suv_family", "van_cargo", "super_exotic"]
const MANEUVERS := {
	"S": [KEY_S], "S+A": [KEY_S, KEY_A],
	"mano": [KEY_SPACE], "mano+A": [KEY_SPACE, KEY_A],
	"A>mano": [KEY_SPACE, KEY_A],
}
const START_SPEED := 35.0
const MAX_TICKS := 300
const MAX_STOP_SECONDS := 4.5
const MAX_HANDBRAKE_YAW := 1.2
## Deriva por arquetipo: ángulo mínimo y máximo (grados) y piso de guiñada (rad/s).
## "scene" y "sedan" son compactos.
const COMPACT_DRIFT := [32.0, 38.0, 0.38]
const PICKUP_DRIFT := [30.0, 34.5, 0.34]
const EXECUTIVE_DRIFT := [39.0, 45.0, 0.42]
const COUPE_DRIFT := [45.5, 50.0, 0.52]
const VAN_DRIFT := [27.0, 31.0, 0.31]
const DRIFTS := {"own": COUPE_DRIFT, "sports": COUPE_DRIFT, "aston_gt": COUPE_DRIFT,
	"super_exotic": COUPE_DRIFT, "suv": PICKUP_DRIFT, "suv_family": PICKUP_DRIFT,
	"ls400": EXECUTIVE_DRIFT, "truck": VAN_DRIFT, "tow": VAN_DRIFT, "van_cargo": VAN_DRIFT}
const MAX_OWN_BRAKE_SLIP_DEG := 40.0
const MAX_RELEASED_SLIP_DEG := 12.0
## El sedán propio cabecea al clavarse y despega el eje trasero un instante.
const OWN_REAR_AIR_TICKS := 15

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
		await _release(kind)
	_expect(_done == KINDS.size() * MANEUVERS.size(), "todas las maniobras completadas")
	print("PLAYER_BRAKE_CHECKS: %s" % ("OK" if _fails.is_empty() else "FAIL %s" % [_fails]))
	quit(1 if not _fails.is_empty() else 0)


func _spawn(kind: String) -> VehicleBody3D:
	var car: VehicleBody3D = null
	if kind == "own":
		car = load(OWN_SCENE).instantiate()
	elif kind == "scene":
		car = load(SEDAN_SCENE).instantiate()
	else:
		car = load(FACTORY).create(kind)
	root.add_child(car)
	car.global_position = Vector3(0, 1, 0)
	car.controlled = true
	await _wait(90)
	car.linear_velocity = Vector3(0, 0, -START_SPEED)
	car.get_node("VehicleExtras").reset_impact()  # el lanzamiento no es un choque
	# Sin conductor no hay control aéreo que enderece el coche y tape un vuelco.
	car.get_node("VehicleExtras")._driver = null
	await _wait(20)
	return car


func _brake(kind: String, maneuver: String) -> void:
	var car := await _spawn(kind)
	if maneuver == "A>mano":
		_press([KEY_A], true)
		await _wait(30)
	_press(MANEUVERS[maneuver], true)
	var yaw_max := 0.0
	var slip_max := 0.0
	var rear_air := 0
	var min_up := 1.0
	var stop := -1.0
	var front_brake := 0.0
	for i in MAX_TICKS:
		await physics_frame
		rear_air += int(not car._rear_left.is_in_contact() and not car._rear_right.is_in_contact())
		min_up = minf(min_up, car.global_transform.basis.y.y)
		front_brake = maxf(front_brake, car._front_left.brake)
		yaw_max = maxf(yaw_max, absf(car.angular_velocity.y))
		slip_max = maxf(slip_max, _slip(car))
		if car.linear_velocity.length() < 0.7:
			stop = i / 60.0
			break
	_press(MANEUVERS[maneuver], false)
	var label := "%s %s" % [kind, maneuver]
	print("%-20s rear_air=%d min_up=%.2f stop=%.2f v_end=%.1f front_brake=%.0f yaw=%.2f slip=%.0f" % [
		label, rear_air, min_up, stop, car.linear_velocity.length(), front_brake, yaw_max, rad_to_deg(slip_max)])
	_expect(min_up > 0.9, label + ": no vuelca")
	_expect(rear_air <= (OWN_REAR_AIR_TICKS if kind == "own" else 0), label + ": eje trasero en el suelo")
	if maneuver.contains("mano"):
		_check_handbrake(kind, maneuver, stop, front_brake, yaw_max, rad_to_deg(slip_max))
	else:
		_check_pedal(kind, maneuver, stop, rad_to_deg(slip_max))
	_done += 1
	car.queue_free()
	await _wait(2)


## Piso de guiñada al segundo, aún ganando ángulo; a los dos, deriva asentada. Uno más tras soltar.
func _release(kind: String) -> void:
	var car := await _spawn(kind)
	var keys: Array = MANEUVERS["mano+A"]
	_press(keys, true)
	await _wait(60)
	var entry_yaw := car.angular_velocity.y
	await _wait(60)
	var held_yaw := car.angular_velocity.y
	var held_slip := rad_to_deg(_slip(car))
	_press(keys, false)
	var slip_max := 0.0
	for i in 60:
		await physics_frame
		slip_max = maxf(slip_max, rad_to_deg(_slip(car)))
	var slip_end := rad_to_deg(_slip(car))
	var label := kind + " suelta"
	print("%-20s yaw_1s=%.2f yaw_2s=%.2f slip=%.0f slip_max=%.0f slip_1s=%.0f v=%.1f" % [
		label, entry_yaw, held_yaw, held_slip, slip_max, slip_end, car.linear_velocity.length()])
	var drift: Array = DRIFTS.get(kind, COMPACT_DRIFT)
	_expect(entry_yaw >= drift[2], label + ": piso de guiñada al entrar")
	_expect(held_slip >= drift[0], label + ": sostiene la deriva")
	_expect(slip_max <= drift[1], label + ": la deriva no crece")
	_expect(slip_end < MAX_RELEASED_SLIP_DEG, label + ": se endereza")
	car.queue_free()
	await _wait(2)


## Ángulo entre el morro y la marcha. Casi parado la dirección no significa nada.
func _slip(car: VehicleBody3D) -> float:
	if car.linear_velocity.length() < 3.0:
		return 0.0
	return (-car.global_transform.basis.z).angle_to(car.linear_velocity)


func _check_pedal(kind: String, maneuver: String, stop: float, slip_deg: float) -> void:
	var label := "%s %s" % [kind, maneuver]
	if maneuver == "S":
		_expect(stop > 0.0 and stop < MAX_STOP_SECONDS, label + ": se detiene a tiempo")
	elif kind == "own":
		_expect(slip_deg <= MAX_OWN_BRAKE_SLIP_DEG, label + ": sin trompo")


func _check_handbrake(kind: String, maneuver: String, stop: float, front_brake: float,
		yaw_max: float, slip_deg: float) -> void:
	var label := "%s %s" % [kind, maneuver]
	_expect(front_brake == 0.0, label + ": freno de mano solo atrás")
	_expect(yaw_max < MAX_HANDBRAKE_YAW, label + ": guiñada acotada")
	if maneuver == "mano":
		_expect(stop > 0.0, label + ": se detiene en recto")
		_expect(slip_deg < 5.0, label + ": no se cruza en recto")
		return
	var drift: Array = DRIFTS.get(kind, COMPACT_DRIFT)
	_expect(slip_deg >= drift[0] and slip_deg <= drift[1], label + ": deriva en rango")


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
