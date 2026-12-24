extends Node
## Hito 5, arquitectura: comercios de banqueta y azoteas. Mide las piezas que se dibujan
## contra los edificios y los nodos que cuelgan de la ciudad viva. El render de headless
## no guarda las transformaciones de los MultiMesh: en vivo se cuentan instancias.
## Los topes van aparte, en h5_speed_bump_checks.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const EPS := 0.02
const DAY := 120.0
const NIGHT := 330.0
const HEADROOM := 2.2
const MOVE_SECONDS := 3.0  # algo más de lo que tarda la cortina
## Puertas que nada debe tapar: sentido de la cara en Z y medio ancho, por solar.
const DOORS := [[-1.0, 4.2], [1.0, 4.7]]

var _tree: SceneTree
var _district: Node
var _check: Callable
var _done := false
var _started := false
var _clock: Node
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
var _lib := {"building_detail_composer": null, "shop_materials": null, "shop_names": null,
	"chunk_builder": null}


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started:
		return
	_started = true
	for script: String in _lib:
		_lib[script] = load("res://scripts/world/%s.gd" % script)
	_clock = _tree.root.get_node("DayNight")
	_check_pieces()
	_check_signs()
	await _check_live_city()
	await _check_shutters()
	_done = true


## Cada caja o tambor de cada manzana, contra los solares que levanta la ciudad.
func _check_pieces() -> void:
	var bad := {"calzada": 0, "paso": 0, "puerta": 0, "hundida": 0, "suelta": 0}
	var total := 0
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if CityConfig.is_harbor(col, row):
				continue
			var lots: Array[Dictionary] = []
			if not CityConfig.is_core(col, row):
				lots = _lib.chunk_builder.lots(col, row)
			var batches := {}
			_lib.building_detail_composer.fill(col, row, batches, lots)
			var boxes: Array[AABB] = []
			for at: Transform3D in batches.values().reduce(func(all: Array, list: Array) -> Array: return all + list, []):
				boxes.append(Transform3D(Basis(), -CityConfig.block_center(col, row)) * at
					* AABB(Vector3.ONE * -0.5, Vector3.ONE))
			total += boxes.size()
			_judge(boxes, _solids(col, row), bad)
	_check.call(total > 8000 and bad["calzada"] == 0,
		"hito 5: ninguna de las %d piezas de fachada y azotea sale de la acera" % total)
	_check.call(bad["paso"] == 0, "hito 5: toldos y rótulos dejan 2,2 m libres sobre la acera")
	_check.call(bad["puerta"] == 0, "hito 5: ninguna pieza tapa el portal ni las puertas de los locales")
	_check.call(bad["hundida"] + bad["suelta"] == 0,
		"hito 5: toda pieza se apoya en su muro o su techo sin hundirse (%s)" % [bad])


func _solids(col: int, row: int) -> Array[AABB]:
	var out: Array[AABB] = []
	for lot in 2:
		var plan := Building.footprint(col, row, lot)
		var size := Vector3(plan.x, _lib.building_detail_composer.height(col, row, lot)
			+ _lib.building_detail_composer._cornice(col, row), plan.y)
		out.append(AABB(Building.LOT_OFFSETS[lot] + Vector3(-size.x * 0.5,
			CityConfig.SIDEWALK_HEIGHT, -size.z * 0.5), size))
	return out


func _judge(boxes: Array[AABB], solids: Array[AABB], bad: Dictionary) -> void:
	var curb := AABB(Vector3(-18.0, 0.0, -18.0), Vector3(36.0, 400.0, 36.0))
	for box in boxes:
		var middle := box.get_center()
		bad["calzada"] += int(not curb.encloses(box))
		bad["paso"] += int(box.position.y < CityConfig.SIDEWALK_HEIGHT + HEADROOM
			and not solids.any(func(solid: AABB) -> bool: return solid.grow(0.1).encloses(box)))
		for i in solids.size():
			var bite := solids[i].intersection(box).size
			bad["hundida"] += int(minf(bite.x, minf(bite.y, bite.z)) > 0.06)
			var side: float = DOORS[i][0]
			var face := solids[i].get_center() + Vector3(0.0, 0.0, side * solids[i].size.z * 0.5)
			bad["puerta"] += int((middle.z - face.z) * side > EPS and box.position.y < 3.0
				and absf(middle.x - face.x) < DOORS[i][1] + box.size.x * 0.5)
	var resting := solids.duplicate()
	var count := -1
	while count != boxes.size():
		count = boxes.size()
		for i in range(count - 1, -1, -1):
			if resting.any(func(base: AABB) -> bool: return base.grow(EPS).intersects(boxes[i])):
				resting.append(boxes.pop_at(i))
	bad["suelta"] += count


func _check_signs() -> void:
	var fits := true
	var seen := {}
	var cell: Vector2i = _lib.shop_names.CELL
	var board: Vector3 = _lib.building_detail_composer.SIGN_SIZE
	for zone: StringName in _lib.shop_names.NAMES:
		for i in _lib.shop_names.NAMES[zone].size():
			seen[_lib.shop_names.NAMES[zone][i]] = true
			var letters: MeshInstance3D = _lib.shop_names.letters(zone, i)
			var sheet: Image = letters.mesh.surface_get_material(0).albedo_texture.get_image()
			var ink := sheet.get_region(Rect2i(Vector2i(0, cell.y * i), cell)).get_used_rect()
			fits = fits and AABB(-board * 0.5, board).encloses(letters.mesh.get_aabb()) \
				and sheet.has_mipmaps() and ink.size.x > 150 and Rect2i(Vector2i.ZERO, cell).grow(-1).encloses(ink)
			letters.free()
	_check.call(seen.size() == 32 and fits, "hito 5: los 32 nombres caben enteros en su rótulo y no se rompen de lejos")
	var lit: Array = _clock._emissives.map(func(entry: Dictionary) -> Material: return entry["material"].get_ref())
	var inks: Array = _lib.shop_names._meshes.values().map(func(list: Array) -> Material: return list[0].surface_get_material(0))
	_check.call(lit.has(_lib.shop_materials.showcase()) and inks.size() == 4 and inks.all(lit.has),
		"hito 5: vitrinas y letras de los cuatro barrios siguen el ciclo solar")


## Vitrinas, letreros y cortinas bajo un nodo. Una cortina con alcance destapa la vitrina.
func _count(root: Node) -> Vector3i:
	var out := Vector3i.ZERO
	var inks: Array = _lib.shop_names._meshes.values().reduce(func(all: Array, list: Array) -> Array: return all + list, [])
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D:
			out.z += int(inks.has(node.mesh))
		elif node.is_in_group(&"shop_shutters"):
			out.y += node.multimesh.instance_count * int(node.visibility_range_end == 0.0)
		elif node is MultiMeshInstance3D and node.multimesh.mesh.surface_get_material(0) == _lib.shop_materials.showcase():
			out.x += node.multimesh.instance_count
	return out


func _shops(blocks: Array) -> int:
	return blocks.reduce(func(sum: int, key: Vector2i) -> int:
		return sum + _lib.building_detail_composer.bays(key.x, key.y).size(), 0)


func _check_live_city() -> void:
	var streaming := _district.get_node("CityStreaming")
	while not streaming.is_settled():
		await _tree.process_frame
	var wanted := _shops(streaming._chunks.keys())
	_check.call(wanted > 10 and _count(streaming) == Vector3i.ONE * wanted,
		"hito 5: el streaming monta vitrina, cortina y letrero de sus %d comercios" % wanted)
	var drums := 0
	var batches := {}
	for key: Vector2i in streaming._chunks:
		_lib.building_detail_composer.fill(key.x, key.y, batches, _lib.chunk_builder.lots(key.x, key.y))
	for node: MultiMeshInstance3D in streaming.find_children("*", "MultiMeshInstance3D", true, false):
		drums += node.multimesh.instance_count * int(node.multimesh.mesh is CylinderMesh)
	_check.call(drums > 10 and drums == batches[_lib.building_detail_composer.RooftopDetails._drum()].size(),
		"hito 5: el streaming levanta los %d tambores de tinacos y ventiladores de azotea" % drums)
	var core := _district.find_child("BuildingDetails", true, false)
	var blocks := range(12).map(func(i: int) -> Vector2i: return Vector2i(i % 4, i / 4))
	_check.call(core != null and _count(core) == Vector3i(1, 1, 0) * _shops(blocks) and _shops(blocks) > 10,
		"hito 5: el núcleo también tiene comercios con cortina")
	_check.call(core != null and core.find_children("*", "Light3D", true, false).is_empty(),
		"hito 5: los rótulos no traen luces propias, solo material emisivo")


func _shutters(state: float) -> bool:
	return _tree.get_nodes_in_group(&"shop_shutters").all(func(node: Node3D) -> bool:
		return absf(node.scale.y - state) < 0.05)


## Las cortinas obedecen a la hora, y una manzana que se levanta de noche nace cerrada.
func _check_shutters() -> void:
	var saved: float = _clock.time_of_day
	var holder := Node3D.new()
	_tree.root.add_child(holder)
	_clock.set_time(DAY)
	await _tree.create_timer(MOVE_SECONDS).timeout
	var opened := _shutters(0.0)
	_clock.set_time(NIGHT)
	var moving := _shutters(0.0)
	_lib.chunk_builder.build_collision(CityConfig.COLS_MIN, CityConfig.ROWS_MIN, holder)
	var born: Array = holder.find_children("Shutters", "MultiMeshInstance3D", true, false)
	_check.call(born.size() == 1 and born[0].scale.y == 1.0,
		"hito 5: una manzana que carga de noche nace con la cortina cerrada")
	holder.free()
	await _tree.create_timer(MOVE_SECONDS).timeout
	_check.call(opened and moving and _shutters(1.0),
		"hito 5: las cortinas están abiertas de día y bajan despacio al anochecer")
	_clock.set_time(saved)
