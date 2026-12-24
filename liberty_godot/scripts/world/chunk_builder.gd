extends RefCounted
## Construye una manzana del streaming. La geometría no cuelga del chunk: se
## acumula en lotes por material que city_streaming.gd comparte entre todas las
## manzanas cercanas (unas pocas llamadas de dibujo para todo el anillo). Aquí
## se generan los datos deterministas, las colisiones y los occluders.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Occluders := preload("res://scripts/world/occluders.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const Furniture := preload("res://scripts/world/block_furniture.gd")
const FacadeAccess := preload("res://scripts/world/facade_access.gd")
const Profile := preload("res://scripts/world/chunk_district_profile.gd")

const SIDEWALK_SIZE := 36.0
const SIDEWALK_Y := 0.18
## Altura de los postes de alumbrado y separación del borde de la acera.
const LAMP_HEIGHT := 5.2
## Pegada al borde de la acera (la manzana mide 36 m y los lotes llegan a 17):
## así nunca nace dentro de una esquina de edificio.
const LAMP_INSET := 17.2
## Alto del volumen técnico de azotea (su planta la da rooftop_scale).
const ROOFTOP_HEIGHT := 1.2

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


## Dos solares por manzana: planta y fachada de BuildingVarietySolver, y
## arquetipo, pisos, azotea y neón del perfil de su barrio. El anillo lejano usa los mismos valores para que el
## relevo de LOD no cambie la silueta. Se llama al levantar un chunk, no por frame.
static func lots(col: int, row: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index in Building.LOT_OFFSETS.size():
		var plan: Vector2 = Building.footprint(col, row, index)
		var height: float = Profile.height(col, row, index)
		out.append({
			"size": Vector3(plan.x, height, plan.y),
			"offset": Building.LOT_OFFSETS[index],
			"height": height,
			"rooftop": Profile.rooftop_scale(col, row, index),
			"neon": Profile.has_neon(col, row, index, height),
			"facade": Building.facade_slot(col, row, index),
		})
	return out


## Añade la geometría de la manzana a los lotes compartidos por material.
static func fill_batches(col: int, row: int, batches: Dictionary) -> void:
	var center := CityConfig.block_center(col, row)
	_append(batches, sidewalk_material(),
		Vector3(SIDEWALK_SIZE, SIDEWALK_Y, SIDEWALK_SIZE),
		center + Vector3(0.0, SIDEWALK_Y * 0.5, 0.0))
	var level := Economy.level_of(Economy.district_of(col, row))
	var trim := Vector3(Economy.cornice_overhang(level), Economy.cornice_height(level), 0.0)
	var neon := neon_material(col, row)
	var access := Economy.has_access(col, row)
	var block_lots := lots(col, row)
	for i in block_lots.size():
		_append_lot(batches, block_lots[i], center, trim, neon if block_lots[i]["neon"] else null,
			i == 0 and access)
	for corner in [Vector3(-LAMP_INSET, 0.0, -LAMP_INSET),
			Vector3(LAMP_INSET, 0.0, LAMP_INSET)]:
		var foot: Vector3 = center + (corner as Vector3) + Vector3(0.0, SIDEWALK_Y, 0.0)
		_append(batches, roof_material(),
			Vector3(0.16, LAMP_HEIGHT, 0.16),
			foot + Vector3(0.0, LAMP_HEIGHT * 0.5, 0.0))
		_append(batches, lamp_head_material(), Vector3(0.55, 0.16, 0.55),
			foot + Vector3(0.0, LAMP_HEIGHT + 0.12, 0.0))
	# Mobiliario por barrio de PropDensitySolver (mismos lotes por material).
	for piece in Furniture.pieces(col, row):
		_append(batches, piece["mat"], piece["size"], piece["pos"])


## Un edificio: fachada, azotea, cornisa (trim.x vuelo, trim.y alto), banda de
## neón si `neon` no es nulo y portal en la cara sur si `access`.
static func _append_lot(batches: Dictionary, lot: Dictionary, center: Vector3,
		trim: Vector3, neon: Material, access: bool) -> void:
	var size: Vector3 = lot["size"]
	var base: Vector3 = center + (lot["offset"] as Vector3) \
		+ Vector3(0.0, SIDEWALK_Y + size.y * 0.5, 0.0)
	_append(batches, PbrMaterials.facade(lot["facade"]), size, base)
	var roof_frac: float = lot["rooftop"]
	_append(batches, roof_material(),
		Vector3(size.x * roof_frac, ROOFTOP_HEIGHT, size.z * roof_frac),
		base + Vector3(0.0, (size.y + ROOFTOP_HEIGHT) * 0.5, 0.0))
	# Cornisa: remate horizontal que da escala al edificio y se funde en el
	# mismo lote del tejado (una llamada de dibujo para todas las manzanas).
	_append(batches, roof_material(),
		Vector3(size.x * trim.x, trim.y, size.z * trim.x),
		base + Vector3(0.0, size.y * 0.5 + trim.y * 0.5, 0.0))
	if neon != null:
		var band := Vector3(size.x * 0.62, 0.24, 0.14)
		var band_pos := base \
			+ Vector3(0.0, -size.y * 0.5 + 3.4, -size.z * 0.5 - 0.09)
		_append(batches, neon, band, band_pos)
	if access:
		_append(batches, roof_material(), Vector3(1.6, 2.4, 0.1),
			base + Vector3(0.0, -size.y * 0.5 + 1.2, -size.z * 0.5 - 0.06))


## Sombra de la manzana para el segundo anillo: una caja por edificio, sin
## colisión ni mobiliario. La caja arranca en el asfalto (y = 0) y crece los
## 18 cm de la acera para que su techo coincida con el del detalle, y se encoge
## un 3 % en planta para no solaparse con las fachadas ni hacer z-fighting.
static func fill_low_batches(col: int, row: int, batches: Dictionary) -> void:
	var center := CityConfig.block_center(col, row)
	var level := Economy.level_of(Economy.district_of(col, row))
	var cornice := Economy.cornice_height(level)
	var overhang := Economy.cornice_overhang(level)
	for lot in lots(col, row):
		var size: Vector3 = lot["size"]
		var low := Vector3(size.x * 0.97,
			size.y + CityConfig.SIDEWALK_HEIGHT, size.z * 0.97)
		var base: Vector3 = center + (lot["offset"] as Vector3) \
			+ Vector3(0.0, low.y * 0.5, 0.0)
		_append(batches, PbrMaterials.facade(lot["facade"]), low, base)
		_append(batches, roof_material(),
			Vector3(size.x * 0.97 * overhang, cornice, size.z * 0.97 * overhang),
			base + Vector3(0.0, low.y * 0.5 + cornice * 0.5, 0.0))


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
	if Economy.has_access(col, row):
		_add_access(root, col, row)
	# Los postes también frenan: una forma fina por farola en el borde de acera.
	for corner in [Vector3(-LAMP_INSET, 0.0, -LAMP_INSET),
			Vector3(LAMP_INSET, 0.0, LAMP_INSET)]:
		var foot: Vector3 = center + (corner as Vector3) + Vector3(0.0, SIDEWALK_Y, 0.0)
		_add_shape(body, Vector3(0.16, LAMP_HEIGHT, 0.16),
			foot + Vector3(0.0, LAMP_HEIGHT * 0.5, 0.0))
	# El mobiliario sólido son formas del mismo cuerpo: ningún cuerpo nuevo.
	for piece in Furniture.pieces(col, row):
		if piece["solid"]:
			_add_shape(body, piece["size"], piece["pos"])
	return root


## Interfono del portal que fill_batches dibuja en el primer solar. Cuelga de la
## manzana, así que se libera con ella al descargarla.
static func _add_access(root: Node3D, col: int, row: int) -> void:
	var lot: Dictionary = lots(col, row)[0]
	var access := FacadeAccess.new()
	access.name = "FacadeAccess"
	access.position = CityConfig.block_center(col, row) + (lot["offset"] as Vector3) \
		+ Vector3(0.0, SIDEWALK_Y + 1.05, -(lot["size"] as Vector3).z * 0.5 - 0.06)
	root.add_child(access)
	access.setup(Economy.access_kind(col, row), 0.0, false)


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
