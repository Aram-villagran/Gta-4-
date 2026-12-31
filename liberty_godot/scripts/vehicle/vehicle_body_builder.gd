extends RefCounted
## Carrocería de un vehículo de la fábrica: la pintura del barrio sobre la piel
## curva de vehicles/visual, los haces de los faros y las luces de señal.
## "Chassis" es solo la caja de medida que leen por nombre los extras, la policía
## y el repintado: no se dibuja. Los faros son parte de la chapa y aquí quedan
## sus marcas. Los SpotLight3D no se crean en headless.

const VehicleVisuals := preload("res://scripts/vehicle/vehicle_visuals.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const HEADLIGHT_COLOR := Color(1.0, 0.96, 0.86)
const SPOT_RANGE := 22.0
const SPOT_ANGLE := 34.0
const SPOT_ENERGY := 2.0
## Centro del volumen del chasis: lo fija traffic_factory desde siempre.
const BODY_CENTER_Y := -0.05


## Construye la carrocería completa sobre un cuerpo ya configurado.
static func build(body: VehicleBody3D, profile: Dictionary) -> void:
	var model := str(body.get("vehicle_class"))
	var paint := AutomotiveShader.paint(profile, model)
	var box := BoxMesh.new()
	box.size = profile["size"]
	box.material = paint
	var chassis := MeshInstance3D.new()
	chassis.name = "Chassis"
	chassis.mesh = box
	chassis.position.y = BODY_CENTER_Y
	body.add_child(chassis)
	BezierCarBody.attach(body, profile, model, paint)
	add_headlights(body, Vector3(box.size.x * 0.36, box.size.y * 0.2, -box.size.z * 0.5))
	var visuals := VehicleVisuals.new()
	visuals.name = "VehicleVisuals"
	body.add_child(visuals)


## `at` es el faro derecho en el espacio del vehículo.
static func add_headlights(body: Node3D, at: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		var lamp := Node3D.new()
		lamp.name = "Headlight" + suffix
		lamp.position = Vector3(at.x * side, at.y, at.z)
		body.add_child(lamp)
		_add_beam(body, "HeadlightBeam" + suffix, lamp.position)


## Dos focos por vehículo como máximo y ninguno sin render.
static func _add_beam(body: Node3D, node_name: String, position3: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var beam := SpotLight3D.new()
	beam.name = node_name
	beam.position = position3
	beam.light_color = HEADLIGHT_COLOR
	beam.light_energy = SPOT_ENERGY
	beam.spot_range = SPOT_RANGE
	beam.spot_angle = SPOT_ANGLE
	beam.shadow_enabled = false
	# Mismo corte que VehicleLightingController, sin gastar un _process por coche.
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 40.0
	beam.distance_fade_length = 5.0
	body.add_child(beam)
