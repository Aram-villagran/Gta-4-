extends Node
## Verificación determinista de la segunda parte del Hito 4: arquitectura y
## mobiliario por barrio, cola incremental de lotes y reparto por celdas.
## El render de headless no guarda las transformaciones de los MultiMesh, así
## que aquí se miden nodos e instance_count. Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const ChunkBatchQueue := preload("res://scripts/world/chunk_batch_queue.gd")
const Profile := preload("res://scripts/world/chunk_district_profile.gd")
const RenderOpt := preload("res://scripts/world/render_optimizer.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const BUILDER_PATH := "res://scripts/world/chunk_builder.gd"
const FURNITURE_PATH := "res://scripts/world/block_furniture.gd"
const EPS := 0.001
const NAMES: Array[StringName] = [&"centro", &"residencial", &"industrial", &"puerto"]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _traffic := TrafficFreeze.new()
var _builder: GDScript = null
var _filled: Array[Vector2i] = []


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	_traffic.freeze(_tree)
	_builder = load(BUILDER_PATH)
	_check_architecture()
	_check_silhouette()
	_check_furniture()
	_check_queue()
	_check_split()
	_check_live_city()
	_traffic.thaw()


## Manzanas que levanta el streaming: ni núcleo ni lámina del puerto.
func _outer_blocks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if not CityConfig.is_core(col, row) and not CityConfig.is_harbor(col, row):
				out.append(Vector2i(col, row))
	return out


func _check_architecture() -> void:
	var floors := {}
	var warehouses := {}
	var blocks := {}
	var annex_ok := true
	for key in _outer_blocks():
		var zone := Profile.district(key.x, key.y)
		blocks[zone] = int(blocks.get(zone, 0)) + 1
		floors[zone] = float(floors.get(zone, 0.0)) + float(Profile.floors(key.x, key.y, 0))
		warehouses[zone] = int(warehouses.get(zone, 0)) + int(Profile.is_warehouse(key.x, key.y, 0))
		annex_ok = annex_ok and Profile.floors(key.x, key.y, 1) <= Profile.floors(key.x, key.y, 0)
	for zone in NAMES:
		floors[zone] = float(floors[zone]) / float(blocks[zone])
	_check.call(floors[&"centro"] > floors[&"residencial"] * 1.8 \
		and floors[&"residencial"] > floors[&"industrial"] * 1.3,
		"hito 4b: pisos medios centro > residencial > industrial (%s)" % [floors])
	_check.call(warehouses[&"centro"] == 0 and warehouses[&"residencial"] == 0 \
		and warehouses[&"industrial"] > 20 and warehouses[&"puerto"] > 20,
		"hito 4b: las naves solo salen en industria y puerto (%s)" % [warehouses])
	_check.call(annex_ok, "hito 4b: el anexo nunca supera los pisos del edificio principal")
	_check.call(float(Profile.FLOOR_HEIGHT[&"puerto"]) > float(Profile.FLOOR_HEIGHT[&"industrial"]),
		"hito 4b: las naves del puerto tienen más altura por piso que las industriales")


## lots() es lo que levantan detalle, colisión y anillo lejano.
func _check_silhouette() -> void:
	var heights := true
	var footprints := true
	for key in _outer_blocks():
		var lots: Array[Dictionary] = _builder.call("lots", key.x, key.y)
		for i in lots.size():
			var size: Vector3 = lots[i]["size"]
			heights = heights and is_equal_approx(size.y, Profile.height(key.x, key.y, i))
			footprints = footprints and Vector2(size.x, size.z) == Building.footprint(key.x, key.y, i)
	_check.call(heights, "hito 4b: chunk_builder levanta la altura del perfil en todas las manzanas")
	_check.call(footprints, "hito 4b: la planta de los solares no cambia (facade_anchors sigue válido)")


func _check_furniture() -> void:
	var furniture: GDScript = load(FURNITURE_PATH)
	var crate_mat: Material = furniture.call("crate_material")
	var crates_by := {}
	var density := {}
	var inside := true
	var clear := true
	for key in _outer_blocks():
		var center := CityConfig.block_center(key.x, key.y)
		var zone := Profile.district(key.x, key.y)
		var lots: Array[Dictionary] = _builder.call("lots", key.x, key.y)
		var pieces: Array[Dictionary] = furniture.call("pieces", key.x, key.y)
		for piece in pieces:
			var local: Vector3 = (piece["pos"] as Vector3) - center
			var half: Vector3 = (piece["size"] as Vector3) * 0.5
			inside = inside and maxf(absf(local.x) + half.x, absf(local.z) + half.z) \
				<= CityConfig.BLOCK_SIZE * 0.5 and local.y - half.y >= CityConfig.SIDEWALK_HEIGHT - EPS
			clear = clear and not _hits_lot(local, half, lots)
			crates_by[zone] = int(crates_by.get(zone, 0)) + int(piece["mat"] == crate_mat)
		density[zone] = Profile.slot_count(key.x, key.y)
	_check.call(inside, "hito 4b: el mobiliario se apoya en la acera (0,18 m) y no pisa la calzada (14 m)")
	_check.call(clear, "hito 4b: ningún mueble atraviesa un edificio")
	_check.call(int(crates_by[&"centro"]) == 0 and int(crates_by[&"residencial"]) == 0 \
		and int(crates_by[&"puerto"]) > int(crates_by[&"industrial"]) \
		and density[&"centro"] > density[&"residencial"] and density[&"residencial"] > density[&"industrial"],
		"hito 4b: densidad por barrio %s y cajas solo en puerto e industria %s" % [density, crates_by])


func _hits_lot(local: Vector3, half: Vector3, lots: Array[Dictionary]) -> bool:
	for lot in lots:
		var offset: Vector3 = lot["offset"]
		var size: Vector3 = lot["size"]
		if absf(local.x - offset.x) < half.x + size.x * 0.5 - EPS \
				and absf(local.z - offset.z) < half.z + size.z * 0.5 - EPS:
			return true
	return false


func _count_fill(col: int, row: int, batches: Dictionary) -> void:
	_filled.append(Vector2i(col, row))
	_builder.call("fill_low_batches", col, row, batches)


## Plazo ya vencido: cada step() hace el mínimo, así que no depende del reloj.
func _check_queue() -> void:
	var root := Node3D.new()
	add_child(root)
	var queue := ChunkBatchQueue.new(root, "Test", false, _count_fill)
	for col in range(-4, 5):
		for row in range(-9, 0):
			queue.add(Vector2i(col, row))
	var origin := CityConfig.block_center(0, -5)
	var steps := 0
	var most := 0
	var near_ready_at := 0
	while queue.pending_cells() > 0 and steps < 500:
		var before := _filled.size()
		queue.step(0, origin)
		steps += 1
		most = maxi(most, _filled.size() - before)
		if near_ready_at == 0 and root.get_child_count() > 0:
			near_ready_at = steps
	_check.call(most == 1 and steps > 81 and _filled.size() == 81,
		"hito 4b: 81 manzanas se reparten en %d pasos, %d por paso como mucho" % [steps, most])
	var near := ChunkBatchQueue.cell_of(Vector2i(0, -5))
	_check.call(ChunkBatchQueue.cell_of(_filled[0]) == near and near_ready_at <= 10,
		"hito 4b: la celda del jugador queda lista primero (paso %d)" % near_ready_at)
	_filled.clear()
	queue.remove(Vector2i(4, -1))
	var settled := queue.step(ChunkBatchQueue.NO_DEADLINE, origin)
	_check.call(settled and _filled.is_empty() and _instances(root) == 80 * 4,
		"hito 4b: quitar una manzana solo revuelca su celda (%d cajas)" % _instances(root))
	root.free()


func _instances(root: Node) -> int:
	var total := 0
	for node in root.get_children():
		if node is MultiMeshInstance3D and not node.is_queued_for_deletion():
			total += (node as MultiMeshInstance3D).multimesh.instance_count
	return total


func _check_split() -> void:
	var root := Node3D.new()
	add_child(root)
	var transforms: Array[Transform3D] = []
	for i in 12:
		transforms.append(Transform3D(Basis(), Vector3(float(i % 4) * 100.0 + 5.0, 0.0, 5.0)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = MultiMesh.new()
	instance.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	instance.multimesh.instance_count = transforms.size()
	root.add_child(instance)
	var parts := RenderOpt.split_multimesh_by_cell(instance, 100.0, transforms)
	_check.call(parts == 4 and root.get_child_count() == 4 and _instances(root) == 12 \
		and instance.multimesh.instance_count == 3,
		"hito 4b: split_multimesh_by_cell reparte 12 instancias en %d celdas" % parts)
	root.free()


## La ciudad en marcha: marcas viales y detalle repartidos en varias celdas.
func _check_live_city() -> void:
	var stream := _district.get_node_or_null("CityStreaming")
	var lanes := stream.get_node_or_null("LaneMarkings") if stream != null else null
	var split := lanes != null and (lanes.get_meta(&"split_parts", []) as Array).size() >= 24
	var cells := {}
	if stream != null:
		for node in stream.get_node("Detail").get_children():
			cells[String(node.name).get_slice("_", 1) + String(node.name).get_slice("_", 2)] = true
	_check.call(split and cells.size() >= 4,
		"hito 4b: la ciudad reparte marcas y detalle por celdas (%d de detalle)" % cells.size())
