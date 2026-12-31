extends RefCounted
## Construcción procedural de la fachada, interior, estanterías y luces de la tienda 24/7.
## Sin class_name: se importa mediante preload().

const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")


static func build(store: Node3D, anchor: Vector3, interior_y: float,
		shelf_count: int, shelf_spacing: float, neon_color: Color, lamp_color: Color,
		shelf_meshes: Array[MeshInstance3D],
		shelf_shapes: Array[CollisionShape3D]) -> Dictionary:
	var neon := _material(neon_color, 4.0)
	var panel := _material(Color(0.05, 0.06, 0.07), 0.0)
	_build_facade(store, neon, panel, neon_color)
	var interior := _build_interior(store, anchor, interior_y, shelf_count,
		shelf_spacing, neon, panel, neon_color, lamp_color, shelf_meshes, shelf_shapes)
	return {"neon": neon, "panel": panel, "interior": interior}


static func _build_facade(store: Node3D, neon: StandardMaterial3D,
		panel: StandardMaterial3D, neon_color: Color) -> void:
	_add_static(store, "Facade", Vector3(8.0, 4.0, 0.6),
		Vector3(0.0, 2.0, 0.0), PbrMaterials.plaster())
	_add_mesh(store, "StoreWindow", Vector3(3.1, 1.5, 0.12),
		Vector3(-2.2, 2.15, -0.34), panel)
	_add_mesh(store, "DoorGlass", Vector3(1.5, 2.5, 0.12),
		Vector3(0.0, 1.25, -0.34), panel)
	_add_mesh(store, "DoorHandle", Vector3(0.07, 0.5, 0.07),
		Vector3(0.55, 1.2, -0.42), PbrMaterials.metal())
	_add_mesh(store, "Awning", Vector3(8.4, 0.14, 1.2),
		Vector3(0.0, 3.72, -0.85), panel)
	_add_mesh(store, "NeonStrip", Vector3(7.4, 0.09, 0.09),
		Vector3(0.0, 3.02, -0.42), neon)
	_add_label(store, "24/7", Vector3(0.0, 3.4, -0.5), neon_color, 0.02)
	ThresholdSlab.build(store, Vector3(0.0, -0.17, -1.6), Vector3(5.0, 0.3, 3.4))
	var light := OmniLight3D.new()
	light.name = "SignLight"
	light.light_color = neon_color
	light.light_energy = 2.6
	light.omni_range = 8.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, 3.3, -1.2)
	store.add_child(light)


static func _build_interior(store: Node3D, anchor: Vector3, interior_y: float,
		shelf_count: int, shelf_spacing: float, neon: StandardMaterial3D,
		panel: StandardMaterial3D, neon_color: Color, lamp_color: Color,
		shelf_meshes: Array[MeshInstance3D],
		shelf_shapes: Array[CollisionShape3D]) -> Node3D:
	var interior := Node3D.new()
	interior.name = "Interior"
	interior.visible = false
	interior.set_process(false)
	store.add_child(interior)
	interior.global_position = Vector3(anchor.x, interior_y, anchor.z)
	_build_interior_shell(interior, neon, panel)
	_build_interior_fixtures(interior, shelf_count, shelf_spacing, neon_color,
		lamp_color, shelf_meshes, shelf_shapes)
	return interior


static func _build_interior_shell(interior: Node3D, neon: StandardMaterial3D,
		panel: StandardMaterial3D) -> void:
	var concrete := PbrMaterials.concrete()
	var plaster := PbrMaterials.plaster()
	_add_static(interior, "Floor", Vector3(14.0, 0.3, 10.0),
		Vector3(0.0, -0.15, 0.0), concrete)
	_add_static(interior, "Ceiling", Vector3(14.0, 0.2, 10.0),
		Vector3(0.0, 3.1, 0.0), panel)
	_add_static(interior, "BackWall", Vector3(14.0, 3.2, 0.3),
		Vector3(0.0, 1.6, -4.85), plaster)
	for side in [-1.0, 1.0]:
		_add_static(interior, "SideWall%d" % int(side), Vector3(0.3, 3.2, 10.0),
			Vector3(float(side) * 6.85, 1.6, 0.0), plaster)
		_add_static(interior, "FrontWall%d" % int(side),
			Vector3(6.2, 3.2, 0.3), Vector3(float(side) * 3.9, 1.6, 4.85), plaster)
		_add_static(interior, "Fridge%d" % int(side), Vector3(1.6, 2.6, 0.9),
			Vector3(float(side) * 5.8, 1.3, -3.9), PbrMaterials.metal())
	_add_static(interior, "Lintel", Vector3(1.6, 0.8, 0.3),
		Vector3(0.0, 2.8, 4.85), plaster)
	_add_static(interior, "Counter", Vector3(6.0, 1.0, 0.9),
		Vector3(0.0, 0.5, -3.9), PbrMaterials.wood())
	_add_mesh(interior, "Register", Vector3(0.9, 0.55, 0.6),
		Vector3(2.1, 1.28, -3.9), panel)
	_add_mesh(interior, "RegisterGlow", Vector3(0.7, 0.06, 0.4),
		Vector3(2.1, 1.6, -3.9), neon)


static func _build_interior_fixtures(interior: Node3D, shelf_count: int,
		shelf_spacing: float, neon_color: Color, lamp_color: Color,
		shelf_meshes: Array[MeshInstance3D],
		shelf_shapes: Array[CollisionShape3D]) -> void:
	for i in shelf_count:
		_build_shelf(interior, i, shelf_spacing, neon_color,
			shelf_meshes, shelf_shapes)
	_add_label(interior, "ABIERTO 24 H", Vector3(0.0, 2.1, -3.9), neon_color, 0.006, 56)
	_add_label(interior, "SALIDA", Vector3(0.0, 2.55, 4.55), neon_color, 0.006, 56)
	for i in 3:
		var lamp := OmniLight3D.new()
		lamp.name = "Lamp%d" % i
		lamp.light_color = lamp_color
		lamp.light_energy = 2.2
		lamp.omni_range = 8.0
		lamp.shadow_enabled = false
		lamp.position = Vector3(-3.5 + 3.5 * float(i), 2.75, 0.4)
		interior.add_child(lamp)


static func _build_shelf(interior: Node3D, index: int, shelf_spacing: float,
		neon_color: Color, shelf_meshes: Array[MeshInstance3D],
		shelf_shapes: Array[CollisionShape3D]) -> void:
	var x := -4.5 + shelf_spacing * float(index)
	var shelf := _add_static(interior, "Shelf%d" % index,
		Vector3(2.2, 1.8, 0.7), Vector3(x, 0.9, -0.9), PbrMaterials.metal())
	shelf_meshes.append(shelf.get_child(0) as MeshInstance3D)
	shelf_shapes.append(shelf.get_child(1) as CollisionShape3D)
	_add_label(interior, "OFERTA", Vector3(x, 2.1, -0.9), neon_color, 0.006, 56)


static func _material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = energy
	return material


static func _add_label(parent: Node3D, text: String, pos: Vector3, color: Color,
		pixel: float, font_size := 96) -> void:
	var label := Label3D.new()
	label.text = text
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.font_size = font_size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.02, 0.03, 0.02)
	# Fijo a su pared: el de la fachada mira a la calle (-Z) y el de salida, al cuarto.
	label.rotation.y = PI if text in ["24/7", "SALIDA"] else 0.0
	label.position = pos
	parent.add_child(label)


## Patrón de club nocturno: StaticBody3D + BoxShape3D + malla hija con BoxMesh.
static func _add_static(parent: Node3D, box_name: String, size: Vector3,
		pos: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	parent.add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


static func _add_mesh(parent: Node3D, box_name: String, size: Vector3,
		pos: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	parent.add_child(instance)
	return instance
