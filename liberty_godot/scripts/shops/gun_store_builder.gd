extends RefCounted
## Construcción procedural de la geometría, letreros y luz de la armería.
## Sin class_name: se importa mediante preload().


static func build_store(store: Node3D, depth: float, width: float, height: float,
		station_spacing: float, station_x: float, station_order: Array[String],
		labels: Dictionary, prices: Dictionary, station_z: Array[float]) -> void:
	_build_shell(store, depth, width, height)
	_build_counter(store, station_spacing, station_x, station_order,
		labels, prices, station_z)
	_add_light(store, depth, height)


static func _build_shell(store: Node3D, depth: float, width: float, height: float) -> void:
	var walls := PbrMaterials.plaster()
	var floors := PbrMaterials.concrete()
	var metal := PbrMaterials.metal()
	# Suelo, tres paredes y techo: la fachada queda abierta hacia -X.
	_static_box(store, "Floor", Vector3(depth, 0.2, width),
		Vector3(depth * 0.5, -0.1, 0.0), floors)
	_static_box(store, "BackWall", Vector3(0.3, height, width),
		Vector3(depth - 0.15, height * 0.5, 0.0), walls)
	for side in [-1.0, 1.0]:
		_static_box(store, "SideWall%d" % int(side), Vector3(depth, height, 0.3),
			Vector3(depth * 0.5, height * 0.5,
				side * (width * 0.5 - 0.15)), walls)
	_static_box(store, "Roof", Vector3(depth + 0.2, 0.3, width + 0.2),
		Vector3(depth * 0.5, height + 0.15, 0.0), walls)
	# Rótulo exterior sobre la entrada, orientado hacia la acera (-X).
	_mesh_box(store, "SignBoard", Vector3(0.12, 0.8, 7.2),
		Vector3(-0.08, height - 0.35, 0.0), metal)
	var sign := _add_sign(store, "StoreSign", "ARMERÍA",
		Vector3(-0.16, height - 0.35, 0.0), -PI * 0.5)
	sign.font_size = 72
	sign.pixel_size = 0.008


static func _build_counter(store: Node3D, station_spacing: float, station_x: float,
		station_order: Array[String], labels: Dictionary, prices: Dictionary,
		station_z: Array[float]) -> void:
	var wood := PbrMaterials.wood()
	var wood_top := PbrMaterials.wood()
	var marker := _material(Color(1.0, 0.74, 0.25), 0.4, 0.1)
	marker.emission_enabled = true
	marker.emission = Color(1.0, 0.62, 0.16)
	marker.emission_energy_multiplier = 2.0
	# Mostrador de madera frente a la acera y puestos a lo largo de él.
	_static_box(store, "Counter", Vector3(0.8, 1.05, 7.2),
		Vector3(1.2, 0.525, 0.0), wood)
	_mesh_box(store, "CounterTop", Vector3(0.95, 0.08, 7.3),
		Vector3(1.2, 1.09, 0.0), wood_top)
	station_z.clear()
	for i in station_order.size():
		var item: String = station_order[i]
		var z := (float(i) - 2.5) * station_spacing
		station_z.append(z)
		_mesh_box(store, "Marker%d" % i, Vector3(0.34, 0.06, 0.34),
			Vector3(1.2, 1.16, z), marker)
		_add_sign(store, "Station%d" % i, "%s\n$%d" % [labels[item], int(prices[item])],
			Vector3(station_x, 2.0, z), 0.0, true)


static func _add_light(store: Node3D, depth: float, height: float) -> void:
	# Luz interior cálida, sin sombras para no encarecer la escena.
	var light := OmniLight3D.new()
	light.name = "InteriorLight"
	light.light_color = Color(1.0, 0.8, 0.52)
	light.light_energy = 3.0
	light.omni_range = 10.0
	light.shadow_enabled = false
	light.position = Vector3(depth * 0.5, height - 0.35, 0.0)
	store.add_child(light)


static func _add_sign(parent: Node3D, sign_name: String, text: String,
		position3: Vector3, yaw: float, billboard: bool = false) -> Label3D:
	var label := Label3D.new()
	label.name = sign_name
	label.text = text
	label.font_size = 38
	label.pixel_size = 0.005
	label.modulate = Color(1.0, 0.94, 0.8)
	label.outline_size = 9
	label.outline_modulate = Color(0.06, 0.04, 0.02)
	label.position = position3
	label.rotation.y = yaw
	if billboard:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(label)
	return label


static func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


static func _mesh_box(parent: Node3D, box_name: String, size: Vector3,
		position3: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _static_box(parent: Node3D, box_name: String, size: Vector3,
		position3: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	parent.add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
