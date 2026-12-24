extends "res://tools/mx_live_checks.gd"
## Conducción por arquetipo medida en la física, no en la tabla: cinco coches y el
## sedán propio derivan a la vez con freno de mano y giro, y la van sube el bordillo
## que la dejaba clavada. La frenada en recta la cubre tools/player_brake_checks.gd.
## Pista aislada, fuera del mapa.

const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
const TRACK := Vector3(-3000.0, 0.0, 3000.0)
const LANE := 200.0
const START_SPEED := 35.0
## Deriva sostenida a los 2 s, en grados. Ningún rango pisa al vecino.
const DRIFT := {
	"van_cargo": Vector2(27.0, 31.0), "suv_family": Vector2(31.0, 34.0),
	"hatch_econ": Vector2(34.0, 38.0), "ls400": Vector2(39.0, 45.0),
	"aston_gt": Vector2(46.0, 50.0), "own": Vector2(46.0, 50.0)}
const CURB_HEIGHT := 0.18
const CURB_FRONT := 320.0

var _ground: StaticBody3D = null


func run() -> void:
	_player.global_position = TRACK + Vector3(0.0, 2.0, 400.0)
	_player.active = false
	_ground = StaticBody3D.new()
	_box(Vector3(4000.0, 2.0, 4000.0), TRACK + Vector3.DOWN)
	_box(Vector3(200.0, CURB_HEIGHT, 40.0), TRACK + Vector3(0.0, CURB_HEIGHT * 0.5, CURB_FRONT - 20.0))
	_district.add_child(_ground)
	await _check_drift()
	await _check_curb()
	_check_debris()
	_ground.queue_free()
	_player.active = true


func _box(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	_ground.add_child(collision)


func _track_car(kind: String, at: Vector3) -> VehicleBody3D:
	var car: VehicleBody3D = load(OWN_SCENE).instantiate() if kind == "own" \
		else load(FACTORY_PATH).create(kind)
	car.position = TRACK + at
	_district.add_child(car)
	car.controlled = true
	return car


func _keys(codes: Array[int], pressed: bool) -> void:
	for code in codes:
		var event := InputEventKey.new()
		event.physical_keycode = code as Key
		event.pressed = pressed
		Input.parse_input_event(event)


func _wait(ticks: int) -> void:
	for _i in ticks:
		await _tree.physics_frame


func _check_drift() -> void:
	var cars := {}
	for kind in DRIFT:
		cars[kind] = _track_car(kind, Vector3((cars.size() - 2.5) * LANE, 1.0, 0.0))
	await _wait(90)
	for car: VehicleBody3D in cars.values():
		car.linear_velocity = Vector3(0.0, 0.0, -START_SPEED)
		car.get_node("VehicleExtras").reset_impact()  # el lanzamiento no es un choque
	await _wait(20)
	_keys([KEY_SPACE, KEY_A], true)
	await _wait(120)
	for kind in cars:
		var car: VehicleBody3D = cars[kind]
		var slip := rad_to_deg((-car.global_transform.basis.z).angle_to(car.linear_velocity))
		_check.call(slip >= DRIFT[kind].x and slip <= DRIFT[kind].y,
			"conducción mx: %s sostiene una deriva de %.0f°" % [kind, slip])
	_keys([KEY_SPACE, KEY_A], false)
	for car in cars.values():
		car.queue_free()


## Arrancan con el morro (2.7 m) pegado al bordillo, de frente y a 57° de la
## perpendicular: sin ayuda no se mueven de ahí.
func _check_curb() -> void:
	var vans := {
		"de frente": _track_car("van_cargo", Vector3(0.0, 1.0, CURB_FRONT + 2.75)),
		"en diagonal": _track_car("van_cargo", Vector3(40.0, 1.0, CURB_FRONT + 3.3))}
	vans["en diagonal"].rotation.y = -1.0
	await _wait(60)
	_keys([KEY_W], true)
	await _wait(300)
	_keys([KEY_W], false)
	for way in vans:
		var van: VehicleBody3D = vans[way]
		var past := TRACK.z + CURB_FRONT - van.global_position.z
		_check.call(past > 3.0 and van.global_position.y > CURB_HEIGHT + 0.7,
			"conducción mx: la van sube %s y desde parado un bordillo de 0.18 m (avanza %.1f m)" % [way, past])
		van.queue_free()


## La pieza suelta de un choque no pasa por el origen, donde lanzaba al jugador.
func _check_debris() -> void:
	var born: Array[Vector3] = []
	var holder := Node3D.new()
	holder.child_entered_tree.connect(func(body: Node3D) -> void: born.append(body.position))
	_district.add_child(holder)
	load("res://scripts/visual/impact_fx.gd").debris(holder, "Debris",
		Transform3D(Basis.IDENTITY, TRACK), Vector3.ONE, null, Vector3.ZERO)
	_check.call(born == [TRACK], "conducción mx: los restos de un choque nacen en el coche %s" % [born])
	holder.queue_free()
