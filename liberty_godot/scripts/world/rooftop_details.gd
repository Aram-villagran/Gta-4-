extends RefCounted
## Detalles ligeros de azotea para el núcleo 4 × 3 del distrito.
##
## Lee los edificios ya generados cuando el distrito está montado. Si el módulo
## se construye antes (o sobre un padre vacío), usa los mismos solares
## deterministas que district_builder.gd (BuildingVarietySolver).
## Solo se visten azoteas altas y cada pieza queda dentro de la huella del
## techo. Mallas y materiales se comparten. No hay cuerpos físicos ni procesos.
##
## Fuera del núcleo, fill() suma tinacos, antenas y aires a los lotes del streaming:
## también en azoteas bajas, que son las que se ven desde la banqueta.

const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const MIN_ROOF := 15.0
const MIN_SIDE := 7.0
## Los dos solares por manzana de district_builder.
const Building := preload("res://scripts/world/building_variety_solver.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")

## Equipo de azotea de cada barrio, uno por esquina a partir de una al azar del hash.
const KITS := {
	&"centro": [&"aire", &"antena", &"aire"],
	&"residencial": [&"tinaco", &"antena", &"tinaco"],
	&"industrial": [&"aire", &"tinaco", &"aire"],
	&"puerto": [&"tinaco", &"aire", &"antena"],
}
const CORNERS: Array[Vector2] = [
	Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
## Del borde del techo al centro de la pieza: cabe entre él y el volumen técnico.
const INSET := Vector2(0.85, 0.75)
const SKIP_CHANCE := 0.25
const HASH_INDEX := 60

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


## Mismos solares que levanta district_builder.gd con BuildingVarietySolver.
static func _fallback() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for col in 4:
		for row in 3:
			var base := CityConfig.block_center(col, row)
			for lot in Building.LOT_OFFSETS.size():
				var plan: Vector2 = Building.footprint(col, row, lot)
				var size := Vector3(plan.x, Building.height(col, row, lot), plan.y)
				var center := base + Building.LOT_OFFSETS[lot] \
					+ Vector3(0.0, CityConfig.SIDEWALK_HEIGHT + size.y * 0.5, 0.0)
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
	# Prefijo "_": RenderOptimizer no agrupa nodos con grupos públicos.
	roof.add_to_group(&"_rooftop")
	root.add_child(roof)
	var hx := size.x * 0.5 - 1.4
	var hz := size.z * 0.5 - 1.2
	_hvac(roof, Vector3(-hx, 0.0, hz))
	_antenna(roof, Vector3(hx, 0.0, hz))
	if size.y >= 20.0:
		_tank(roof, Vector3(hx, 0.0, -hz))


## Azotea de un solar del streaming (`spec` de chunk_builder.lots) sobre la losa de
## su cornisa. Son cajas y tambores de los lotes por celda: ningún nodo nuevo.
static func fill(col: int, row: int, lot: int, spec: Dictionary, batches: Dictionary) -> void:
	var size: Vector3 = spec["size"]
	var edge := Vector2(size.x, size.z) * 0.5 - INSET
	var cornice := Economy.cornice_height(Economy.level_of(Economy.district_of(col, row)))
	var top := CityConfig.block_center(col, row) + (spec["offset"] as Vector3) \
		+ Vector3.UP * (CityConfig.SIDEWALK_HEIGHT + size.y + cornice)
	var salt := HASH_INDEX + lot * 4
	var first := int(CityConfig.chunk_value(col, row, salt) * 4.0)
	var kit: Array = KITS[CityConfig.neighborhood(col, row)]
	for i in kit.size():
		if CityConfig.chunk_value(col, row, salt + 1 + i) >= SKIP_CHANCE:
			var corner := CORNERS[(first + i) % 4] * edge
			_fill_unit(kit[i], top + Vector3(corner.x, 0.0, corner.y), batches)


static func _fill_unit(kind: StringName, foot: Vector3, batches: Dictionary) -> void:
	var metal := PbrMaterials.roof()
	match kind:
		&"tinaco":
			_add(batches, metal, foot, 0.0, Vector3(1.1, 0.6, 1.1))
			_add(batches, _drum(), foot, 0.6, Vector3(1.05, 1.2, 1.05))
			_add(batches, _drum(), foot, 1.8, Vector3(0.5, 0.12, 0.5))
		&"aire":
			_add(batches, metal, foot, 0.0, Vector3(1.2, 0.12, 0.9))
			_add(batches, casing(), foot, 0.12, Vector3(1.3, 0.9, 1.0))
			_add(batches, _drum(), foot, 1.02, Vector3(0.8, 0.06, 0.8))
		&"antena":
			_add(batches, metal, foot, 0.0, Vector3(0.06, 3.4, 0.06))
			for i in 3:
				_add(batches, metal, foot, 2.5 + 0.35 * i, Vector3(1.3 - 0.3 * i, 0.04, 0.04))


## Pieza unitaria apoyada `base` metros por encima de `foot`.
static func _add(batches: Dictionary, key: Resource, foot: Vector3, base: float,
		size: Vector3) -> void:
	(batches.get_or_add(key, []) as Array).append(
		Transform3D(Basis.from_scale(size), foot + Vector3(0.0, base + size.y * 0.5, 0.0)))


## Chapa clara de los aires, que comparte la cubierta de lámina de los comercios.
static func casing() -> StandardMaterial3D:
	return _mat("casing")


## Tambor unitario de plástico negro: tinacos, sus tapas y ventiladores.
static func _drum() -> CylinderMesh:
	if not _meshes.has("drum"):
		var mesh := CylinderMesh.new()
		mesh.height = 1.0
		mesh.radial_segments = 12
		mesh.rings = 1
		mesh.material = _mat("plastic")
		_meshes["drum"] = mesh
	return _meshes["drum"]


static func _hvac(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "HVAC", &"_rooftop_hvac", at)
	_box(unit, "hvac_casing", Vector3(1.6, 0.9, 1.2),
		Vector3(0.0, 0.57, 0.0), "casing")
	for sz in [-0.42, 0.42]:
		_box(unit, "hvac_skid", Vector3(1.4, 0.12, 0.16),
			Vector3(0.0, 0.06, sz), "dark")
	_cyl(unit, "hvac_fan", 0.45, 0.07, Vector3(0.0, 1.055, 0.0), "dark", 12)


static func _tank(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "WaterTank", &"_rooftop_water_tank", at)
	for sx in [-0.55, 0.55]:
		for sz in [-0.55, 0.55]:
			_box(unit, "tank_leg", Vector3(0.1, 1.0, 0.1),
				Vector3(sx, 0.5, sz), "metal")
	_box(unit, "tank_platform", Vector3(1.5, 0.08, 1.5),
		Vector3(0.0, 1.04, 0.0), "dark")
	_cyl(unit, "tank_body", 0.72, 1.3, Vector3(0.0, 1.73, 0.0), "tank", 16)
	_cyl(unit, "tank_lid", 0.78, 0.08, Vector3(0.0, 2.42, 0.0), "metal", 16)


static func _antenna(parent: Node3D, at: Vector3) -> void:
	var unit := _group(parent, "Antenna", &"_rooftop_antenna", at)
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
		"plastic":
			material.albedo_color = Color(0.05, 0.05, 0.06)
			material.roughness = 0.6
		_:
			material.albedo_color = Color(0.42, 0.5, 0.55)
			material.metallic = 0.3
			material.roughness = 0.45
	_mats[key] = material
	return material
