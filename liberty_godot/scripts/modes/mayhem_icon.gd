extends RefCounted
## Constructor procedural del icono del modo FRENESÍ.
## Sin class_name: se importa mediante preload().


static func build() -> Node3D:
	var icon := Node3D.new()
	icon.name = "MayhemIcon"
	_body(icon)
	_label(icon)
	_glow(icon)
	return icon


static func _body(icon: Node3D) -> void:
	var shell: StandardMaterial3D = _material(Color(0.12, 0.14, 0.12), 0.45, 0.8)
	var neon: StandardMaterial3D = _neon_material(Color(0.25, 1.0, 0.45), 3.0)
	var hot: StandardMaterial3D = _neon_material(Color(1.0, 0.18, 0.12), 2.4)
	var body := BoxMesh.new()
	body.size = Vector3(1.0, 0.28, 0.28)
	body.material = shell
	_add_mesh(icon, "LauncherBody", body, Vector3.ZERO)
	_add_mesh(icon, "LauncherTube", _tube_mesh(0.13, 1.5, neon),
		Vector3(0.0, 0.02, 0.18), true)
	_add_mesh(icon, "Muzzle", _tube_mesh(0.18, 0.16, hot),
		Vector3(0.0, 0.02, 0.95), true)


static func _label(icon: Node3D) -> void:
	var label := Label3D.new()
	label.name = "Label"
	label.text = "FRENESÍ"
	label.font_size = 72
	label.pixel_size = 0.006
	label.modulate = Color(1.0, 0.4, 0.25)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 0.95, 0.0)
	icon.add_child(label)


static func _glow(icon: Node3D) -> void:
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color(1.0, 0.16, 0.1)
	light.light_energy = 2.6
	light.omni_range = 9.0
	light.position = Vector3(0.0, 0.25, 0.4)
	icon.add_child(light)


static func _add_mesh(icon: Node3D, node_name: String, mesh: Mesh,
		position3: Vector3, along_z: bool = false) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if along_z:
		instance.rotation.x = PI * 0.5
	icon.add_child(instance)


static func _tube_mesh(radius: float, height: float,
		material: Material) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	return mesh


static func _material(color: Color, roughness: float,
		metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


static func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = _material(color, 0.35, 0.2)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material
