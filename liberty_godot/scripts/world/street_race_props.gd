extends RefCounted
## Piezas visuales y props de la carrera callejera nocturna.
## Sin class_name: se importa mediante preload().

const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")

## Esquinas de acera: el poste queda fuera de ambas calzadas.
const CORNERS: Array[Vector3] = [
	Vector3(55.0, 0.0, 29.0),
	Vector3(55.0, 0.0, -29.0),
	Vector3(-55.0, 0.0, -29.0),
	Vector3(-55.0, 0.0, 29.0),
]
const NEON_PINK := Color(1.0, 0.16, 0.62)
const NEON_BLUE := Color(0.16, 0.52, 1.0)


static func build_circuit(parent: Node3D) -> void:
	var posts := Node3D.new()
	posts.name = "NeonPosts"
	parent.add_child(posts)
	for i: int in CORNERS.size():
		var wave: int = DayNight.wave_at(CORNERS[i])
		var color: Color = NEON_PINK if i % 2 == 0 else NEON_BLUE
		add_box(posts, "Post%d" % (i + 1), Vector3(0.22, 5.0, 0.22),
			CORNERS[i] + Vector3(0.0, 2.68, 0.0), neon_material(color, 3.4, wave))
		add_neon_light(posts, CORNERS[i] + Vector3(0.0, 4.98, 0.0),
			color, 3.0, 20.0, wave)


static func build_finish_line(parent: Node3D) -> void:
	var gate := Node3D.new()
	gate.name = "FinishLine"
	parent.add_child(gate)
	var wave: int = DayNight.wave_at(Vector3(0.0, 0.0, 25.0))
	var pink: StandardMaterial3D = neon_material(NEON_PINK, 3.2, wave)
	var blue: StandardMaterial3D = neon_material(NEON_BLUE, 3.2, wave)
	add_box(gate, "LinePink", Vector3(1.6, 0.04, 3.9),
		Vector3(0.0, 0.04, 23.05), pink)
	add_box(gate, "LineBlue", Vector3(1.6, 0.04, 3.9),
		Vector3(0.0, 0.04, 26.95), blue)
	for side: float in [-1.0, 1.0]:
		add_box(gate, "GatePost%d" % int(side), Vector3(0.3, 6.0, 0.3),
			Vector3(0.0, 3.0, 25.0 + side * 4.4), blue)
	add_box(gate, "GateBeam", Vector3(0.35, 0.35, 9.1),
		Vector3(0.0, 6.0, 25.0), pink)
	add_neon_light(gate, Vector3(0.0, 5.4, 25.0), NEON_PINK, 3.5, 22.0, wave)
	add_label(parent, "META", Vector3(0.0, 7.5, 25.0), 96, NEON_PINK)
	add_label(parent, "2 VUELTAS", Vector3(0.0, 6.45, 25.0), 64, NEON_BLUE)


static func paint_racer(racer: VehicleBody3D, color: Color) -> void:
	var chassis := racer.get_node_or_null("Chassis") as MeshInstance3D
	if chassis != null and chassis.mesh is BoxMesh:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.4
		BezierCarBody.tint(racer, material)
		DayNight.register_emissive(material, 2.4)
	add_box(racer, "NeonStripe", Vector3(0.6, 0.05, 3.2),
		Vector3(0.0, 0.62, 0.1), neon_material(color, 3.0))


static func neon_material(color: Color, energy: float, wave := -1) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	DayNight.register_emissive(material, energy, wave)
	return material


static func add_box(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	parent.add_child(instance)
	return instance


static func add_neon_light(parent: Node3D, position3: Vector3, color: Color,
		energy: float, light_range: float, wave := -1) -> void:
	var light := OmniLight3D.new()
	light.position = position3
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	parent.add_child(light)
	DayNight.register_light(light, energy, wave)


static func add_label(parent: Node3D, text: String, position3: Vector3,
		size: int, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.018
	label.modulate = color
	label.outline_size = 14
	label.outline_modulate = Color(0.02, 0.01, 0.05)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = position3
	parent.add_child(label)
