extends RefCounted
## Carrocería esculpida de un vehículo de tráfico: volúmenes de chapa, cabina
## acristalada con pilares inclinados, defensas, faldones, retrovisores,
## parrilla, doble escape, faros y pilotos. Solo usa primitivas (BoxMesh,
## CylinderMesh y TorusMesh), los SpotLight3D de los faros no se crean en
## headless. Al terminar funde todas las piezas por material en "BodyShell" y
## deja aparte "Chassis" y los faros, que los extras y el repintado leen por
## nombre y tratan como MeshInstance3D de una sola caja.

const VehicleVisuals := preload("res://scripts/vehicle/vehicle_visuals.gd")
const MeshKit := preload("res://scripts/vehicle/vehicle_mesh_kit.gd")
const VehicleSilhouette := preload("res://scripts/vehicle/vehicle_silhouette.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")

const CLASS_METALLIC := {
	"sedan": 0.5, "suv": 0.55, "sports": 0.78, "truck": 0.32, "tow": 0.4,
	"aston_gt": 0.82, "ls400": 0.55, "corolla": 0.5, "hatch_econ": 0.45,
	"suv_family": 0.55, "van_cargo": 0.32, "super_exotic": 0.9,
}
const GLASS_COLOR := Color(0.05, 0.07, 0.1, 0.42)
const TRIM_COLOR := Color(0.055, 0.06, 0.065)
const CHROME_COLOR := Color(0.66, 0.69, 0.72)
const CALIPER_COLOR := Color(0.72, 0.09, 0.07)
const HEADLIGHT_COLOR := Color(1.0, 0.96, 0.86)
const TAIL_COLOR := Color(0.9, 0.05, 0.04)
const REVERSE_COLOR := Color(0.94, 0.95, 0.9)
const INDICATOR_COLOR := Color(1.0, 0.52, 0.06)
const HEADLIGHT_ENERGY := 2.4
const TAILLIGHT_ENERGY := VehicleVisuals.SignalLights.TAIL_IDLE
const SPOT_RANGE := 22.0
const SPOT_ANGLE := 34.0
const SPOT_ENERGY := 2.0
## Centro del volumen del chasis: lo fija traffic_factory desde siempre.
const BODY_CENTER_Y := -0.05
const SPOKES := 5


## Construye la carrocería completa sobre un cuerpo ya configurado.
static func build(body: VehicleBody3D, profile: Dictionary) -> void:
	var model := str(body.get("vehicle_class"))
	profile = VehicleSilhouette.shape(profile, model)
	var size: Vector3 = profile["size"]
	var mats := _materials(profile, model)
	MeshKit.box(body, "Chassis", Vector3(0.0, BODY_CENTER_Y, 0.0), size, mats["paint"])
	if BezierCarBody.supports(model):
		BezierCarBody.attach(body, profile, model, BODY_CENTER_Y, mats)
	else:
		_build_cabin(body, profile, mats)
	_build_front(body, profile, mats)
	_build_rear(body, profile, mats)
	_build_sides(body, profile, mats)
	VehicleSilhouette.decorate(body, profile, model, mats)
	MeshKit.merge_all(body, ["Chassis", BezierCarBody.NODE_NAME, "HeadlightLeft",
		"HeadlightRight"], "BodyShell")
	var shell := body.get_node_or_null("BodyShell") as MeshInstance3D
	# Presupuesto de iGPU: se comprueba una vez al construir, no por fotograma.
	if shell != null and MeshKit.vertex_count(shell.mesh) > MeshKit.IGPU_VERTEX_BUDGET:
		push_warning("BodyShell %s supera el presupuesto de vértices de iGPU" % model)
	var visuals := VehicleVisuals.new()
	visuals.name = "VehicleVisuals"
	visuals.configure(mats["tail"], mats["reverse"], mats["indicator_left"],
		mats["indicator_right"])
	body.add_child(visuals)


## Cabina acristalada con techo y cuatro pilares inclinados (BoxMesh rotados).
static func _build_cabin(body: VehicleBody3D, profile: Dictionary, mats: Dictionary) -> void:
	var cabin: Vector3 = profile["cabin"]
	var shell := BoxMesh.new()
	shell.size = Vector3(cabin.x * 0.96, cabin.y * 0.94, cabin.z * 0.9)
	shell.material = mats["glass"]
	var instance := MeshInstance3D.new()
	instance.name = "Cabin"
	instance.mesh = shell
	instance.position = Vector3(0.0, float(profile["cabin_y"]), float(profile["cabin_z"]))
	body.add_child(instance)
	MeshKit.box(instance, "Roof", Vector3(0.0, cabin.y * 0.46, 0.0),
		Vector3(cabin.x * 1.01, cabin.y * 0.1, cabin.z * 0.82), mats["paint"])
	for side in [-1.0, 1.0]:
		MeshKit.box(instance, "PillarFront" + _suffix(side),
			Vector3(cabin.x * 0.47 * side, 0.0, -cabin.z * 0.4),
			Vector3(cabin.x * 0.07, cabin.y * 1.04, cabin.z * 0.16), mats["paint"], 0.3)
		MeshKit.box(instance, "PillarRear" + _suffix(side),
			Vector3(cabin.x * 0.47 * side, 0.0, cabin.z * 0.4),
			Vector3(cabin.x * 0.07, cabin.y * 0.98, cabin.z * 0.14), mats["paint"], -0.26)


## Cofre, parrilla, defensa delantera y faros con su haz.
static func _build_front(body: VehicleBody3D, profile: Dictionary,
		mats: Dictionary) -> void:
	var size: Vector3 = profile["size"]
	var cabin: Vector3 = profile["cabin"]
	var front: float = -size.z * 0.5
	var top: float = BODY_CENTER_Y + size.y * 0.5
	var bottom: float = BODY_CENTER_Y - size.y * 0.5
	var nose: float = float(profile["cabin_z"]) - cabin.z * 0.5
	var hood_length: float = maxf(nose - front - 0.1, 0.18)
	if not body.has_node(BezierCarBody.NODE_NAME):
		MeshKit.box(body, "HoodShell", Vector3(0.0, top - size.y * 0.06, front + hood_length * 0.5),
			Vector3(size.x * 0.9, size.y * 0.2, hood_length * 0.96), mats["paint"], -0.03)
	var grille := MeshKit.box(body, "Grille", Vector3(0.0, top - size.y * 0.32, front - 0.02),
		Vector3(size.x * 0.46, size.y * 0.3, 0.06), mats["trim"])
	for i in 3:
		MeshKit.box(grille, "GrilleSlat%d" % i,
			Vector3(0.0, (float(i) - 1.0) * size.y * 0.08, -0.03),
			Vector3(size.x * 0.4, 0.015, 0.02), mats["chrome"])
	MeshKit.box(body, "BumperFront", Vector3(0.0, bottom + size.y * 0.28, front - 0.07),
		Vector3(size.x, size.y * 0.2, 0.18), mats["trim"])
	for side in [-1.0, 1.0]:
		var suffix := _suffix(side)
		MeshKit.box(body, "Headlight" + suffix,
			Vector3(size.x * 0.33 * side, top - size.y * 0.2, front - 0.045),
			Vector3(size.x * 0.3, size.y * 0.16, 0.05), mats["head"])
		_add_beam(body, "HeadlightBeam" + suffix,
			Vector3(size.x * 0.33 * side, top - size.y * 0.2, front - 0.08))


## Cajuela, defensa trasera, pilotos, doble escape y los cuatro intermitentes.
static func _build_rear(body: VehicleBody3D, profile: Dictionary,
		mats: Dictionary) -> void:
	var size: Vector3 = profile["size"]
	var cabin: Vector3 = profile["cabin"]
	var rear: float = size.z * 0.5
	var top: float = BODY_CENTER_Y + size.y * 0.5
	var bottom: float = BODY_CENTER_Y - size.y * 0.5
	var tail: float = float(profile["cabin_z"]) + cabin.z * 0.5
	var deck_length: float = maxf(rear - tail - 0.1, 0.18)
	if not body.has_node(BezierCarBody.NODE_NAME):
		MeshKit.box(body, "TrunkShell", Vector3(0.0, top - size.y * 0.05, rear - deck_length * 0.5),
			Vector3(size.x * 0.9, size.y * 0.2, deck_length * 0.96), mats["paint"], 0.03)
	MeshKit.box(body, "BumperRear", Vector3(0.0, bottom + size.y * 0.28, rear + 0.07),
		Vector3(size.x, size.y * 0.2, 0.18), mats["trim"])
	var exhaust_radius: float = maxf(float(profile["wheel_radius"]) * 0.14, 0.035)
	for side in [-1.0, 1.0]:
		var suffix := _suffix(side)
		MeshKit.box(body, "TailLight" + suffix,
			Vector3(size.x * 0.33 * side, top - size.y * 0.22, rear + 0.04),
			Vector3(size.x * 0.3, size.y * 0.16, 0.05), mats["tail"])
		MeshKit.box(body, "ReverseLight" + suffix,
			Vector3(size.x * 0.13 * side, top - size.y * 0.22, rear + 0.045),
			Vector3(size.x * 0.11, size.y * 0.11, 0.05), mats["reverse"])
		for z: float in [-rear - 0.05, rear + 0.05]:
			MeshKit.box(body, "Indicator" + suffix,
				Vector3(size.x * 0.49 * side, top - size.y * 0.2, z),
				Vector3(size.x * 0.07, size.y * 0.16, 0.05),
				mats["indicator_right" if side > 0.0 else "indicator_left"])
		MeshKit.cylinder(body, "Exhaust" + suffix,
			Vector3(size.x * 0.29 * side, bottom + size.y * 0.1, rear + 0.1),
			exhaust_radius, 0.2, mats["chrome"], PI * 0.5)
	if str(body.get("vehicle_class")) in ["sports", "super_exotic", "aston_gt"]:
		_build_spoiler(body, size, Vector3(0.0, top, rear - 0.28), mats["trim"])


static func _build_spoiler(body: VehicleBody3D, size: Vector3, at: Vector3, trim: Material) -> void:
	MeshKit.box(body, "Spoiler", at + Vector3(0.0, size.y * 0.16, 0.0),
		Vector3(size.x * 0.82, 0.045, 0.22), trim)
	for side in [-1.0, 1.0]:
		MeshKit.box(body, "SpoilerStrut" + _suffix(side),
			at + Vector3(size.x * 0.34 * side, size.y * 0.08, 0.0),
			Vector3(0.05, size.y * 0.16, 0.08), trim)


## Faldones, moldura cromada de cintura y retrovisores.
static func _build_sides(body: VehicleBody3D, profile: Dictionary,
		mats: Dictionary) -> void:
	var size: Vector3 = profile["size"]
	var cabin: Vector3 = profile["cabin"]
	var top: float = BODY_CENTER_Y + size.y * 0.5
	var bottom: float = BODY_CENTER_Y - size.y * 0.5
	var mirror_z: float = float(profile["cabin_z"]) - cabin.z * 0.34
	var mirror_y: float = float(profile["cabin_y"]) - cabin.y * 0.32
	for side in [-1.0, 1.0]:
		var suffix := _suffix(side)
		MeshKit.box(body, "Skirt" + suffix,
			Vector3((size.x * 0.5 + 0.012) * side, bottom + size.y * 0.14, 0.0),
			Vector3(0.04, size.y * 0.18, size.z * 0.56), mats["trim"])
		MeshKit.box(body, "Beltline" + suffix,
			Vector3((size.x * 0.5 + 0.006) * side, top - size.y * 0.26, 0.0),
			Vector3(0.014, 0.018, size.z * 0.58), mats["chrome"])
		MeshKit.box(body, "Mirror" + suffix,
			Vector3((size.x * 0.5 + 0.06) * side, mirror_y, mirror_z),
			Vector3(0.16, 0.07, 0.1), mats["paint"])
		MeshKit.box(body, "MirrorGlass" + suffix,
			Vector3((size.x * 0.5 + 0.02) * side, mirror_y, mirror_z + 0.055),
			Vector3(0.09, 0.05, 0.02), mats["glass"])


## Rueda visual: neumático ancho (lo crea la fábrica), rin de radios, disco y
## pinza. "VisualTire" agrupa lo que gira, la pinza queda fija en la rueda.
static func build_wheel(wheel: VehicleWheel3D, radius: float) -> void:
	if wheel.get_node_or_null("VisualTire") != null:
		return
	var chrome := _metal(CHROME_COLOR, 1.0, 0.18)
	var steel := _metal(Color(0.3, 0.31, 0.33), 0.85, 0.34)
	var visual := MeshInstance3D.new()
	visual.name = "VisualTire"
	wheel.add_child(visual)
	var lip := TorusMesh.new()
	lip.inner_radius = radius * 0.58
	lip.outer_radius = radius * 0.64
	lip.rings = 16
	lip.ring_segments = 8
	lip.material = chrome
	var ring := MeshInstance3D.new()
	ring.name = "RimLip"
	ring.mesh = lip
	ring.rotation = Vector3(0.0, 0.0, PI * 0.5)
	visual.add_child(ring)
	var hub := MeshKit.cylinder(visual, "RimHub", Vector3.ZERO, radius * 0.19,
		radius * 0.9, chrome)
	hub.rotation = Vector3(0.0, 0.0, PI * 0.5)
	for i in SPOKES:
		var angle: float = TAU * float(i) / float(SPOKES)
		MeshKit.box(visual, "Spoke%d" % i,
			Vector3(0.0, cos(angle) * radius * 0.38, sin(angle) * radius * 0.38),
			Vector3(radius * 0.16, radius * 0.62, radius * 0.12), chrome, angle)
	var disc := MeshKit.cylinder(wheel, "BrakeDisc", Vector3.ZERO, radius * 0.52,
		radius * 0.08, steel)
	disc.rotation = Vector3(0.0, 0.0, PI * 0.5)
	MeshKit.box(wheel, "BrakeCaliper", Vector3(0.0, radius * 0.4, radius * 0.16),
		Vector3(radius * 0.34, radius * 0.22, radius * 0.14),
		_metal(CALIPER_COLOR, 0.55, 0.32))
	MeshKit.merge_into(visual)


static func _materials(profile: Dictionary, vehicle_class: String) -> Dictionary:
	var finish := clampf(float(profile.get("finish", 1.0)), 0.35, 1.0)
	var wear := 1.0 - finish
	var paint := VehicleSilhouette.paint(profile, vehicle_class)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = GLASS_COLOR
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.3
	glass.roughness = 0.05
	var trim := _metal(TRIM_COLOR, 0.25 * finish, 0.62 + 0.2 * wear)
	var chrome := _metal(CHROME_COLOR, finish, lerpf(0.16, 0.5, wear))
	return {
		"paint": paint, "glass": glass, "trim": trim, "chrome": chrome,
		"head": _emissive(HEADLIGHT_COLOR, HEADLIGHT_ENERGY),
		"tail": _emissive(TAIL_COLOR, TAILLIGHT_ENERGY, 0.6),
		"reverse": _emissive(REVERSE_COLOR, 0.0, 0.6),
		"indicator_left": _emissive(INDICATOR_COLOR, 0.0, 0.6),
		"indicator_right": _emissive(INDICATOR_COLOR, 0.0, 0.6),
	}


## Aplica una propiedad solo si esta versión de Godot la expone (clearcoat).
static func _try_set(object: Object, property_name: String, value) -> bool:
	for entry in object.get_property_list():
		if entry["name"] == property_name:
			object.set(property_name, value)
			return true
	return false


## `dark` oscurece la lente para que, apagada, no parezca encendida.
static func _emissive(color: Color, energy: float, dark := 0.0) -> StandardMaterial3D:
	var material := _metal(color.darkened(dark), 0.2, 0.24)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


static func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


## Dos focos por vehículo como máximo y ninguno sin render.
static func _add_beam(body: VehicleBody3D, node_name: String, position3: Vector3) -> void:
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


static func _suffix(side: float) -> String:
	return "Right" if side > 0.0 else "Left"
