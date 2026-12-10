extends RefCounted
## Detalles ligeros de azotea para el núcleo 4 × 3 del distrito.
##
## Lee los edificios ya generados cuando el distrito está montado; si el módulo
## se construye antes (o sobre un padre vacío), usa la misma secuencia
## determinista de district_builder.gd (SEED 20261205, lotes 20×16 y 12×12).
## Solo se visten azoteas altas y cada pieza queda dentro de la huella del
## techo. Mallas y materiales se comparten; no hay cuerpos físicos ni procesos.

const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const SIDEWALK_Y := 0.18
const MIN_ROOF := 15.0
const MIN_SIDE := 7.0
## Rejilla del núcleo: centros de manzana y los dos lotes de district_builder.
const GRID_X0 := -75.0
const GRID_Z0 := -50.0
const PITCH := 50.0
const LOT_OFFSETS: Array[Vector3] = [
	Vector3(-7.0, 0.0, -7.0), Vector3(9.0, 0.0, 8.0),
]
const LOT_SIZES: Array[Vector3] = [
	Vector3(20.0, 0.0, 16.0), Vector3(12.0, 0.0, 12.0),
]
## Alturas exactas de los 24 edificios, en orden columna, fila y lote.
const HEIGHTS: Array[float] = [
	24.084463, 9.626028, 20.954546, 12.864344, 24.535225, 11.666864,
	20.352047, 11.663444, 14.235353, 12.102938, 12.219489, 6.688416,
	21.133862, 6.075434, 15.948931, 8.684129, 22.015503, 12.303036,
	11.118002, 11.841692, 15.383881, 12.026142, 24.528090, 6.659956,
]

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func build(parent: Node3D) -> void:
	if parent == null or parent.get_node_or_null(^"RooftopDetails") != null:
		return
	var root := Node3D.new()
	root.name = "RooftopDetails"
	root.add_to_group(&"rooftop_details")
	parent.add_child(root)
	var specs := _scan(parent)
	if specs.is_empty():
		specs = _fallback()
	for index in specs.size():
		_roof(root, specs[index], index)


## Toma centro y tamaño de los StaticBody3D "Building_*" ya existentes.
static func _scan(parent: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node in parent.find_children("Building_*", "StaticBody3D", true, false):
		var body := node as StaticBody3D
		var box: BoxShape3D = null
		for child in body.get_children():
			if child is CollisionShape3D:
				var shape := (child as CollisionShape3D).shape
				if shape is BoxShape3D:
					box = shape as BoxShape3D
					break
		if box == null:
			continue
		out.append({"center": parent.to_local(body.global_position),
			"size": box.size})
	return out


## Misma tabla que genera district_builder.gd con su semilla fija.
static func _fallback() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index := 0
	for col in 4:
		for row in 3:
			var base := Vector3(GRID_X0 + PITCH * col, 0.0,
				GRID_Z0 + PITCH * row)
			for lot in 2:
				var size: Vector3 = LOT_SIZES[lot]
				size.y = HEIGHTS[index]
				index += 1
				var center := base + LOT_OFFSETS[lot] \
					+ Vector3(0.0, SIDEWALK_Y + size.y * 0.5, 0.0)
				out.append({"center": center, "size": size})
	return out


static func _roof(root: Node3D, spec: Dictionary, index: int) -> void:
	var size: Vector3 = spec["size"]
	if size.y < MIN_ROOF or size.x < MIN_SIDE or size.z < MIN_SIDE:
		return
	var center: Vector3 = spec["center"]
	var roof := Node3D.new()
	roof.name = "Roof_%02d" % (index + 1)
	roof.position = Vector3(center.x, center.y + size.y * 0.5 + 0.01, center.z)
	roof.set_meta(&"roof_size", size)
	roof.add_to_group(&"rooftop")
	root.add_child(roof)
	var hx := size.x * 0.5 - 1.4
	var hz := size.z * 0.5 - 1.2
	_hvac(roof, Vector3(-hx, 0.0, hz))
	_antenna(roof, Vector3(hx, 0.0, hz))
	if size.y >= 20.0:
		_tank(roof, Vector3(hx, 0.0, -hz))


static func _hvac(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "HVAC", &"rooftop_hvac", at)
	_box(unit, "hvac_casing", Vector3(1.6, 0.9, 1.2),
		Vector3(0.0, 0.57, 0.0), "casing")
	for sz in [-0.42, 0.42]:
		_box(unit, "hvac_skid", Vector3(1.4, 0.12, 0.16),
			Vector3(0.0, 0.06, sz), "dark")
	_cyl(unit, "hvac_fan", 0.45, 0.07, Vector3(0.0, 1.055, 0.0), "dark", 12)


static func _tank(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "WaterTank", &"rooftop_water_tank", at)
	for sx in [-0.55, 0.55]:
		for sz in [-0.55, 0.55]:
			_box(unit, "tank_leg", Vector3(0.1, 1.0, 0.1),
				Vector3(sx, 0.5, sz), "metal")
	_box(unit, "tank_platform", Vector3(1.5, 0.08, 1.5),
		Vector3(0.0, 1.04, 0.0), "dark")
	_cyl(unit, "tank_body", 0.72, 1.3, Vector3(0.0, 1.73, 0.0), "tank", 16)
	_cyl(unit, "tank_lid", 0.78, 0.08, Vector3(0.0, 2.42, 0.0), "metal", 16)


static func _antenna(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "Antenna", &"rooftop_antenna", at)
	_box(unit, "antenna_base", Vector3(0.5, 0.08, 0.5),
		Vector3(0.0, 0.04, 0.0), "dark")
	_cyl(unit, "antenna_mast", 0.045, 4.2, Vector3(0.0, 2.1, 0.0), "metal", 6)
	for level in [2.5, 3.3]:
		_box(unit, "antenna_arm", Vector3(1.6, 0.04, 0.04),
			Vector3(0.0, level, 0.0), "metal")
		_box(unit, "antenna_arm", Vector3(1.6, 0.04, 0.04),
			Vector3(0.0, level, 0.0), "metal", Vector3(0.0, PI * 0.5, 0.0))


static func _group(parent: Node3D, node_name: String, group: StringName,
		at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = at
	node.add_to_group(group)
	parent.add_child(node)
	return node


static func _box(parent: Node3D, key: String, size: Vector3, pos: Vector3,
		material_key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _mat(material_key)
		_meshes[key] = mesh
	return _part(parent, key, pos, rot)


static func _cyl(parent: Node3D, key: String, radius: float, height: float,
		pos: Vector3, material_key: String, segments := 16) -> MeshInstance3D:
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = segments
		mesh.material = _mat(material_key)
		_meshes[key] = mesh
	return _part(parent, key, pos)


static func _part(parent: Node3D, key: String, pos: Vector3,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = key.to_pascal_case()
	part.mesh = _meshes[key] as Mesh
	part.position = pos
	part.rotation = rot
	part.cast_shadow = SHADOW_OFF
	parent.add_child(part)
	return part


static func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	match key:
		"casing":
			material.albedo_color = Color(0.72, 0.74, 0.76)
			material.metallic = 0.2
			material.roughness = 0.5
		"metal":
			material.albedo_color = Color(0.55, 0.58, 0.62)
			material.metallic = 0.7
			material.roughness = 0.3
		"dark":
			material.albedo_color = Color(0.18, 0.2, 0.23)
			material.metallic = 0.6
			material.roughness = 0.4
		_:
			material.albedo_color = Color(0.42, 0.5, 0.55)
			material.metallic = 0.3
			material.roughness = 0.45
	_mats[key] = material
	return material
