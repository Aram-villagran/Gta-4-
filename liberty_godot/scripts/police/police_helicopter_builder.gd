extends RefCounted
## Construcción procedural del casco, rotores y luces del helicóptero policial.
## Sin class_name: se importa mediante preload().


static func build(host: Node3D, hull_color: Color, trim_color: Color,
		glass_color: Color, metal_color: Color, strobe_energy: float,
		strobe_range: float, searchlight_energy: float,
		searchlight_range: float) -> Dictionary:
	_build_hull(host, hull_color, trim_color, glass_color, metal_color)
	var rotors := _build_rotors(host, metal_color)
	var lights := _build_lights(host, strobe_energy, strobe_range,
		searchlight_energy, searchlight_range)
	return {
		"rotor": rotors["rotor"],
		"tail_rotor": rotors["tail_rotor"],
		"strobe_red": lights["strobe_red"],
		"strobe_blue": lights["strobe_blue"],
		"searchlight": lights["searchlight"],
	}


static func _build_hull(host: Node3D, hull_color: Color, trim_color: Color,
		glass_color: Color, metal_color: Color) -> void:
	var hull := _material(hull_color, 0.6, 0.35)
	var trim := _material(trim_color, 0.4, 0.45)
	var glass := _material(glass_color, 0.35, 0.12)
	var metal := _material(metal_color, 0.7, 0.4)

	_add_box(host, Vector3(2.2, 1.4, 5.0), Vector3.ZERO, hull, "Fuselage")
	var nose := SphereMesh.new()
	nose.radius = 0.95
	nose.height = 1.5
	nose.radial_segments = 16
	nose.rings = 8
	nose.material = hull
	var nose_instance := MeshInstance3D.new()
	nose_instance.name = "Nose"
	nose_instance.mesh = nose
	nose_instance.position = Vector3(0.0, 0.0, -2.4)
	host.add_child(nose_instance)
	_add_box(host, Vector3(1.8, 0.8, 1.4), Vector3(0.0, 0.35, -1.8), glass, "Canopy")
	_add_box(host, Vector3(1.7, 0.16, 5.2), Vector3(0.0, -0.55, 0.0), trim, "Stripe")
	_add_box(host, Vector3(0.45, 0.45, 4.2), Vector3(0.0, 0.25, 3.8), hull, "TailBoom")
	_add_box(host, Vector3(0.16, 1.2, 0.8), Vector3(0.0, 0.85, 5.8), trim, "TailFin")
	_add_box(host, Vector3(1.9, 0.1, 0.6), Vector3(0.0, 0.35, 4.5), metal, "Stabilizer")
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		_add_box(host, Vector3(0.12, 0.12, 3.2), Vector3(0.95 * side, -1.15, 0.2), metal,
			"Skid" + suffix)
		_add_box(host, Vector3(0.1, 0.75, 0.1), Vector3(0.85 * side, -0.75, -1.0), metal,
			"StrutFront" + suffix)
		_add_box(host, Vector3(0.1, 0.75, 0.1), Vector3(0.85 * side, -0.75, 1.2), metal,
			"StrutRear" + suffix)


static func _build_rotors(host: Node3D, metal_color: Color) -> Dictionary:
	var metal := _material(metal_color, 0.7, 0.4)
	_add_cylinder(host, 0.16, 0.9, Vector3(0.0, 0.85, 0.0), metal, "Mast")

	var rotor := MeshInstance3D.new()
	rotor.name = "Rotor"
	var hub := CylinderMesh.new()
	hub.top_radius = 0.7
	hub.bottom_radius = 0.7
	hub.height = 0.1
	hub.radial_segments = 20
	hub.material = metal
	rotor.mesh = hub
	rotor.position = Vector3(0.0, 1.3, 0.0)
	host.add_child(rotor)
	for angle in [0.0, PI * 0.5]:
		var blade := BoxMesh.new()
		blade.size = Vector3(11.0, 0.06, 0.36)
		blade.material = metal
		var blade_instance := MeshInstance3D.new()
		blade_instance.mesh = blade
		blade_instance.rotation.y = angle
		rotor.add_child(blade_instance)

	return {"rotor": rotor, "tail_rotor": _build_tail_rotor(host, metal)}


static func _build_tail_rotor(host: Node3D, metal: Material) -> MeshInstance3D:
	var tail_rotor := MeshInstance3D.new()
	tail_rotor.name = "TailRotor"
	var tail_disc := CylinderMesh.new()
	tail_disc.top_radius = 0.55
	tail_disc.bottom_radius = 0.55
	tail_disc.height = 0.06
	tail_disc.radial_segments = 16
	tail_disc.material = metal
	tail_rotor.mesh = tail_disc
	tail_rotor.position = Vector3(0.3, 0.85, 5.85)
	tail_rotor.rotation = Vector3(0.0, 0.0, PI * 0.5)
	host.add_child(tail_rotor)
	return tail_rotor


static func _build_lights(host: Node3D, strobe_energy: float, strobe_range: float,
		searchlight_energy: float, searchlight_range: float) -> Dictionary:
	var strobe_red := _make_strobe(host, Color(1.0, 0.12, 0.08, 1.0),
		Vector3(-0.95, -0.35, 2.1), strobe_energy, strobe_range)
	strobe_red.name = "StrobeRed"
	var strobe_blue := _make_strobe(host, Color(0.18, 0.38, 1.0, 1.0),
		Vector3(0.95, -0.35, 2.1), strobe_energy, strobe_range)
	strobe_blue.name = "StrobeBlue"

	var searchlight := SpotLight3D.new()
	searchlight.name = "Searchlight"
	searchlight.position = Vector3(0.0, -0.8, -1.5)
	searchlight.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	searchlight.light_color = Color(1.0, 0.97, 0.85, 1.0)
	searchlight.light_energy = searchlight_energy
	searchlight.spot_range = searchlight_range
	searchlight.spot_angle = 18.0
	searchlight.shadow_enabled = false
	host.add_child(searchlight)
	return {
		"strobe_red": strobe_red,
		"strobe_blue": strobe_blue,
		"searchlight": searchlight,
	}


static func _make_strobe(host: Node3D, color: Color, offset: Vector3,
		energy: float, omni_range: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = omni_range
	light.shadow_enabled = false
	light.position = offset
	host.add_child(light)

	var material := _material(color, 0.2, 0.3)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.22, 0.16, 0.22)
	mesh.material = material
	var bulb := MeshInstance3D.new()
	bulb.mesh = mesh
	light.add_child(bulb)
	return light


static func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


static func _add_box(host: Node3D, size: Vector3, offset: Vector3,
		material: Material, node_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = offset
	host.add_child(instance)
	return instance


static func _add_cylinder(host: Node3D, radius: float, height: float,
		offset: Vector3, material: Material, node_name: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = offset
	host.add_child(instance)
	return instance
