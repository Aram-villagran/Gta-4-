extends RefCounted
## Construye una manzana del streaming. La geometría no cuelga del chunk: se
## acumula en lotes por material que city_streaming.gd comparte entre todas las
## manzanas cercanas (unas pocas llamadas de dibujo para todo el anillo). Aquí
## se generan los datos deterministas, las colisiones y los occluders.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Occluders := preload("res://scripts/world/occluders.gd")

const SIDEWALK_SIZE := 36.0
const SIDEWALK_Y := 0.18
## Altura de los postes de alumbrado y separación del borde de la acera.
const LAMP_HEIGHT := 5.2
## Pegada al borde de la acera (la manzana mide 36 m y los lotes llegan a 17):
## así nunca nace dentro de una esquina de edificio.
const LAMP_INSET := 17.2

static var _sidewalk_mat: StandardMaterial3D
static var _roof_mat: StandardMaterial3D
static var _neons: Array[StandardMaterial3D] = []
static var _head_mat: StandardMaterial3D


static func sidewalk_material() -> StandardMaterial3D:
	if _sidewalk_mat == null:
		_sidewalk_mat = PbrMaterials.sidewalk()
	return _sidewalk_mat


static func roof_material() -> StandardMaterial3D:
	if _roof_mat == null:
		_roof_mat = PbrMaterials.roof()
	return _roof_mat


static func facade_material(col: int, row: int) -> StandardMaterial3D:
	var slot := int(CityConfig.chunk_value(col, row, 7) * 3.0) % 3
	return PbrMaterials.facade(slot)


static func neon_material(col: int, row: int) -> StandardMaterial3D:
	if _neons.is_empty():
		var colors: Array[Color] = [
			Color(0.95, 0.32, 0.55),
			Color(0.30, 0.78, 1.00),
			Color(1.00, 0.66, 0.28),
		]
		for color in colors:
			var neon := StandardMaterial3D.new()
			neon.albedo_color = Color(0.05, 0.05, 0.06)
			neon.roughness = 0.35
			neon.emission_enabled = true
			neon.emission = color
			neon.emission_energy_multiplier = 3.5
			_register_emissive(neon, 3.5)
			_neons.append(neon)
	return _neons[int(CityConfig.chunk_value(col, row, 8) * 3.0) % 3]


static func lamp_head_material() -> StandardMaterial3D:
	if _head_mat == null:
		_head_mat = StandardMaterial3D.new()
		_head_mat.albedo_color = Color(1.0, 0.86, 0.62)
		_head_mat.roughness = 0.4
		_head_mat.emission_enabled = true
		_head_mat.emission = Color(1.0, 0.82, 0.55)
		_head_mat.emission_energy_multiplier = 4.0
		_register_emissive(_head_mat, 4.0)
	return _head_mat


## Misma precaución que PbrMaterials: en herramientas con -s no hay autoloads.
static func _register_emissive(material: StandardMaterial3D, energy: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var day_night := tree.root.get_node_or_null("DayNight")
	if day_night != null and day_night.has_method("register_emissive"):
		day_night.call("register_emissive", material, energy)


## Rango de alturas de edificio del barrio: la vivienda es baja, el centro
## comercial levanta torres.
static func _height_range(neighborhood: StringName) -> Vector2:
	match neighborhood:
		&"residencial":
			return Vector2(6.0, 15.0)
		&"industrial":
			return Vector2(5.0, 11.0)
		&"puerto":
			return Vector2(6.0, 14.0)
		_:
			return Vector2(10.0, 30.0)


## Dos solares por manzana, con tamaño y altura deterministas. El anillo lejano
## usa los mismos valores para que el relevo de LOD no cambie la silueta.
static func lots(col: int, row: int) -> Array[Dictionary]:
	var height_range := _height_range(CityConfig.neighborhood(col, row))
	var jitter := func(index: int) -> float:
		return CityConfig.chunk_value(col, row, index)
	var out: Array[Dictionary] = []
	var offsets: Array[Vector3] = [Vector3(-7.0, 0.0, -7.0), Vector3(9.0, 0.0, 8.0)]
	var footprints: Array[Vector3] = [
		Vector3(16.0 + 4.0 * jitter.call(3), 0.0, 13.0 + 4.0 * jitter.call(4)),
		Vector3(10.0 + 4.0 * jitter.call(5), 0.0, 9.0 + 4.0 * jitter.call(6)),
	]
	for index in 2:
		var height := lerpf(height_range.x, height_range.y, jitter.call(index + 1))
		var footprint: Vector3 = footprints[index]
		out.append({
			"size": Vector3(footprint.x, height, footprint.z),
			"offset": offsets[index],
			"height": height,
		})
	return out


## Añade la geometría de la manzana a los lotes compartidos por material.
static func fill_batches(col: int, row: int, batches: Dictionary) -> void:
	var center := CityConfig.block_center(col, row)
	_append(batches, sidewalk_material(),
		Vector3(SIDEWALK_SIZE, SIDEWALK_Y, SIDEWALK_SIZE),
		center + Vector3(0.0, SIDEWALK_Y * 0.5, 0.0))
	var facade := facade_material(col, row)
	var neon := neon_material(col, row)
	var urban := CityConfig.neighborhood(col, row) == &"centro" \
		or CityConfig.neighborhood(col, row) == &"puerto"
	for lot in lots(col, row):
		var size: Vector3 = lot["size"]
		var base: Vector3 = center + (lot["offset"] as Vector3) \
			+ Vector3(0.0, SIDEWALK_Y + size.y * 0.5, 0.0)
		_append(batches, facade, size, base)
		_append(batches, roof_material(),
			Vector3(size.x * 0.35, 1.2, size.z * 0.35),
			base + Vector3(0.0, size.y * 0.5 + 0.6, 0.0))
		if urban and size.y > 6.0:
			var band := Vector3(size.x * 0.62, 0.24, 0.14)
			var band_pos := base \
				+ Vector3(0.0, -size.y * 0.5 + 3.4, -size.z * 0.5 - 0.09)
			_append(batches, neon, band, band_pos)
	for corner in [Vector3(-LAMP_INSET, 0.0, -LAMP_INSET),
			Vector3(LAMP_INSET, 0.0, LAMP_INSET)]:
		var foot: Vector3 = center + (corner as Vector3) + Vector3(0.0, SIDEWALK_Y, 0.0)
		_append(batches, roof_material(),
			Vector3(0.16, LAMP_HEIGHT, 0.16),
			foot + Vector3(0.0, LAMP_HEIGHT * 0.5, 0.0))
		_append(batches, lamp_head_material(), Vector3(0.55, 0.16, 0.55),
			foot + Vector3(0.0, LAMP_HEIGHT + 0.12, 0.0))


## Sombra de la manzana para el segundo anillo: una caja por edificio, sin
## colisión ni mobiliario. La caja arranca en el asfalto (y = 0) y crece los
## 18 cm de la acera para que su techo coincida con el del detalle; se encoge
## un 3 % en planta para no solaparse con las fachadas ni hacer z-fighting.
static func fill_low_batches(col: int, row: int, batches: Dictionary) -> void:
	var center := CityConfig.block_center(col, row)
	var facade := facade_material(col, row)
	for lot in lots(col, row):
		var size: Vector3 = lot["size"]
		var low := Vector3(size.x * 0.97,
			size.y + CityConfig.SIDEWALK_HEIGHT, size.z * 0.97)
		var base: Vector3 = center + (lot["offset"] as Vector3) \
			+ Vector3(0.0, low.y * 0.5, 0.0)
		_append(batches, facade, low, base)


## Colisión de la manzana: un solo cuerpo con una forma por edificio y acera,
## más un occluder de caja por edificio para el culling de oclusión.
static func build_collision(col: int, row: int, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [col, row]
	parent.add_child(root)
	var body := StaticBody3D.new()
	body.name = "Solid"
	root.add_child(body)
	var center := CityConfig.block_center(col, row)
	_add_shape(body, Vector3(SIDEWALK_SIZE, SIDEWALK_Y, SIDEWALK_SIZE),
		center + Vector3(0.0, SIDEWALK_Y * 0.5, 0.0))
	for lot in lots(col, row):
		var size: Vector3 = lot["size"]
		var base: Vector3 = center + (lot["offset"] as Vector3) \
			+ Vector3(0.0, SIDEWALK_Y + size.y * 0.5, 0.0)
		_add_shape(body, size, base)
		Occluders.add_box(root, size, base)
	# Los postes también frenan: una forma fina por farola en el borde de acera.
	for corner in [Vector3(-LAMP_INSET, 0.0, -LAMP_INSET),
			Vector3(LAMP_INSET, 0.0, LAMP_INSET)]:
		var foot: Vector3 = center + (corner as Vector3) + Vector3(0.0, SIDEWALK_Y, 0.0)
		_add_shape(body, Vector3(0.16, LAMP_HEIGHT, 0.16),
			foot + Vector3(0.0, LAMP_HEIGHT * 0.5, 0.0))
	return root


static func _add_shape(body: StaticBody3D, size: Vector3, position3: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = position3
	body.add_child(collision)


static func _append(batches: Dictionary, material: Material, size: Vector3,
		position3: Vector3) -> void:
	var transform := Transform3D(Basis().scaled(size), position3)
	if batches.has(material):
		(batches[material] as Array).append(transform)
	else:
		batches[material] = [transform]
