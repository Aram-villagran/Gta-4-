extends Node
## Locales e interfonos de fuera del núcleo sobre el distrito vivo: sitio, aviso y
## efecto de cada tipo, memoria al soltarlos y núcleo intacto. El jugador va y vuelve
## dentro del mismo cuadro: ni el streaming ni el tráfico notan el viaje.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const PoiTable := preload("res://scripts/world/city_poi_table.gd")
# Ruta y no preload: compilarlo antes de los autoloads rompe el arranque.
const EFFECTS_PATH := "res://tools/hito4_poi_effects.gd"
const EPS := 0.02
const FAR := Vector3(-5000.0, 0.0, -5000.0)
const EYES := Vector3(0.0, 0.95, 0.0)
## Aviso del hub y dónde se planta el jugador, medido desde el ancla.
const PROMPTS := {
	"Store247": ["24/7", -1.6], "ModGarage": ["taller", 1.6], "PawnShop": ["empeño", 1.6],
	"Safehouse": ["piso franco", 5.2], "HotDogCart": ["Perrito", 1.6]}
const KEEP: Array[StringName] = [&"global_position", &"velocity", &"health", &"armor",
	&"active", &"visible", &"collision_layer", &"collision_mask"]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _player: CharacterBody3D = null
var _world: Node = null
var _hub: Node = null
var spawner: Node = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started:
		_started = true
		_run()


func _run() -> void:
	print("[H4P] Locales e interfonos de las manzanas exteriores")
	_player = _tree.get_first_node_in_group(&"player") as CharacterBody3D
	_world = _district.get_node(^"Slice7World")
	_hub = _world.get_node(^"InteractHub")
	spawner = _world.get_node_or_null(^"OuterPois")
	# Un peatón que pase junto al jugador ofrecería su charla en lugar del local.
	var npc := _world.get_node(^"NpcInteraction")
	npc.remove_from_group(&"interactables")
	_check.call(spawner != null and _entries().size() == PoiTable.SITES.size(),
		"hito 4c: el distrito tiene los %d locales exteriores" % PoiTable.SITES.size())
	_check_table()
	# Las suites anteriores dejan al jugador en cualquier sitio y la cámara volviendo
	# de lejos: se parte de la acera del núcleo, con la ciudad ya cargada a su alrededor.
	var home := _player.global_transform
	_player.global_position = _world.get_node(^"Store247").call("door_position") + Vector3.UP
	var stream := _district.get_node(^"CityStreaming")
	await _wait_until(func() -> bool: return stream.call("is_settled") \
		and (stream.call("center_chunk") - CityConfig.chunk_at(_player.global_position)).length() < 2.0 \
		and (spawner == null or spawner.get_child_count() == 1))
	_check_portals(stream)
	if spawner != null:
		await _check_shops()
	_player.global_transform = home
	npc.add_to_group(&"interactables")
	_done = true


func _wait_until(condition: Callable) -> void:
	var limit := Time.get_ticks_msec() + 10000
	while not condition.call() and Time.get_ticks_msec() < limit:
		await _tree.process_frame
	if not condition.call(): _check.call(false, "hito 4c: la ciudad cumple la espera antes de 10 s")


func _check_shops() -> void:
	var money := _tree.root.get_node(^"GlobalMoney")
	var wanted := _tree.root.get_node(^"WantedManager")
	var cash: int = money.get("money")
	var stars: int = wanted.call("get_stars")
	var car: VehicleBody3D = (load("res://scenes/vehicle/sedan.tscn") as PackedScene).instantiate()
	car.freeze = true
	_district.add_child(car)
	wanted.call("clear_wanted")
	await _tree.process_frame
	var before := _census()
	_check.call(before[0] == 1, "hito 4c: con el jugador en el núcleo no hay ningún local exterior montado")
	var effects: RefCounted = load(EFFECTS_PATH).new(self, _check, _tree, _world, car)
	var steps: Array[Callable] = [_check_sites, _check_core]
	for step in steps + (effects.call("steps") as Array[Callable]):
		_away(step)
		spawner.call("refresh", FAR)
		wanted.call("clear_wanted")
		await _tree.process_frame
	var after := _census()
	_check.call(after == before, "hito 4c: al soltarlos no queda ningún nodo, cajero, luz ni marca (%s, antes %s)" % [after, before])
	await _check_timer()
	car.free()
	money.set("money", cash)
	wanted.call("set_stars", stars)


func _entries() -> Array[Dictionary]:
	return spawner.get("_entries") if spawner != null else []


## Lo que un local toca al montarse: hijos, cajeros, luces, marcas y huérfanos.
func _census() -> Array[int]:
	return [spawner.get_child_count(), _world.get_node(^"StreetEconomy").get("_atms").size(),
		_tree.root.get_node(^"DayNight").call("light_count"),
		_tree.get_node_count_in_group(&"map_markers"),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]


## Aparta al jugador, ejecuta el paso y lo deja como estaba en el mismo cuadro.
func _away(step: Callable) -> void:
	var home := {}
	for property in KEEP:
		home[property] = _player.get(property)
	step.call()
	for property in KEEP:
		_player.set(property, home[property])


## Monta el local número `index` de ese tipo como si el jugador llegara a él.
func mount(kind: String, index := 0) -> Node3D:
	for entry in _entries():
		if entry["kind"] == kind:
			if index == 0:
				spawner.call("refresh", entry["position"])
				return entry["node"]
			index -= 1
	return null


## Punto de la acera desde el que se usa el local.
func front(kind: String, node: Node3D) -> Vector3:
	return node.global_position + EYES + Vector3(0.0, 0.0, PROMPTS[kind][1])


## Aviso del HUD en ese punto, sin la caché de 100 ms del hub.
func prompt_at(spot: Vector3) -> String:
	_player.global_position = spot
	_hub.set("_player", null)
	_hub.set("_count", -1)
	return _hub.call("get_prompt", _player)


func press_e() -> String:
	return _hub.call("interact", _player)


func _check_table() -> void:
	var zones := {}
	var blocks := {}
	var outside := true
	for entry in PoiTable.entries():
		var block: Vector2i = entry["block"]
		var zone := CityConfig.neighborhood(block.x, block.y)
		zones[zone] = int(zones.get(zone, 0)) + 1
		blocks[block] = true
		outside = outside and CityConfig.in_bounds(block.x, block.y) \
			and not CityConfig.is_core(block.x, block.y) and not CityConfig.is_harbor(block.x, block.y) \
			and CityConfig.chunk_at(entry["position"]) == block
	_check.call(outside and blocks.size() == PoiTable.SITES.size(),
		"hito 4c: un local por manzana, ninguno en el núcleo ni en la bahía")
	_check.call(zones == {&"residencial": 9, &"industrial": 5, &"puerto": 4},
		"hito 4c: hay locales en los tres barrios exteriores %s" % [zones])


## Un interfono por portal dibujado en cada manzana cargada, y ninguno de más.
func _check_portals(stream: Node) -> void:
	var found := {}
	var nearest: Node3D = null
	var bare := true
	for node in _tree.get_nodes_in_group(&"interactables"):
		if not node.is_queued_for_deletion() and (node.get_script() as Script).resource_path.ends_with("/facade_access.gd"):
			var block := CityConfig.chunk_at((node as Node3D).global_position)
			found[block] = int(found.get(block, 0)) + 1
			if not CityConfig.is_core(block.x, block.y):
				nearest = node
				bare = bare and node.get_child_count() == 0
	var outer := 0
	var exact := true
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			var loaded: bool = stream.call("has_chunk", col, row)
			if loaded or CityConfig.is_core(col, row):
				var expected := int(Economy.has_access(col, row))
				outer += expected * int(loaded)
				exact = exact and int(found.get(Vector2i(col, row), 0)) == expected
	_check.call(exact and bare and outer > 10, "hito 4c: cada portal dibujado tiene un interfono, solo uno y sin doblar la puerta (%d fuera del núcleo)" % outer)
	_away(_call_portal.bind(nearest))


func _call_portal(portal: Node3D) -> void:
	if portal == null:
		_check.call(false, "hito 4c: hay un interfono exterior al que llamar")
		return
	var spot := portal.global_position * Vector3(1.0, 0.0, 1.0) + EYES + Vector3(0.0, 0.18, -1.2)
	var prompt := prompt_at(spot)
	var reply := press_e()
	_check.call(prompt.begins_with("E - ") and reply == portal.get("REPLY_SHOP" if prompt.contains("timbre") else "REPLY_HOME"),
		"hito 4c: el interfono exterior responde a la E (%s)" % reply)
	portal.set("_used", 0)


## Recorre los locales montados de verdad: planta, acceso libre, marca y aviso.
func _check_sites() -> void:
	var fits := true
	var free := true
	var marked := true
	var offered := true
	for entry in _entries():
		spawner.call("refresh", entry["position"])
		var kind: String = entry["kind"]
		var node: Node3D = entry["node"]
		var plan := _plan(node, entry["block"])
		fits = fits and _fits(plan, kind, entry["block"])
		free = free and _is_clear(plan, entry["block"])
		marked = marked and node.is_in_group(&"map_markers") and node.get_meta(&"map_color") == PoiTable.COLORS[kind]
		if PROMPTS.has(kind):
			offered = offered and prompt_at(front(kind, node)).contains(PROMPTS[kind][0])
			offered = offered and prompt_at(front(kind, node) + Vector3(0.0, 0.0, 12.0)) == ""
	_check.call(fits, "hito 4c: cada local toca la fachada real de su manzana sin pisar edificio ni calzada")
	_check.call(free, "hito 4c: ni portales ni mobiliario tapan la entrada de un local")
	_check.call(marked, "hito 4c: cada local montado lleva su punto de color al minimapa")
	_check.call(offered, "hito 4c: 24/7, talleres, empeños, pisos y carritos ofrecen la E en su puerta y no a 12 m")


## Planta visible del local en coordenadas de su manzana, sin el interior enterrado.
func _plan(node: Node3D, block: Vector2i) -> Rect2:
	var center := CityConfig.block_center(block.x, block.y)
	var out := Rect2()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.global_transform * mesh.get_aabb()
		if box.position.y > -50.0:
			var flat := Rect2(box.position.x - center.x, box.position.z - center.z, box.size.x, box.size.z)
			out = flat if not out.has_area() else out.merge(flat)
	return out


func _fits(plan: Rect2, kind: String, block: Vector2i) -> bool:
	var curb := CityConfig.BLOCK_SIZE * 0.5
	var ok := Rect2(-curb, -curb, curb * 2.0, curb * 2.0).grow(EPS).encloses(plan)
	for lot in 2:
		var size := Building.footprint(block.x, block.y, lot)
		var offset: Vector3 = Building.LOT_OFFSETS[lot]
		var solar := Rect2(offset.x - size.x * 0.5, offset.z - size.y * 0.5, size.x, size.y)
		ok = ok and not solar.intersects(plan.grow(-EPS))
	if kind in ["PayNSpray", "Safehouse"]:
		return ok  # van en el patio, sin fachada detrás
	var north := plan.get_center().y < 0.0
	var lot := FacadeAnchors.LOT_LOW if north else FacadeAnchors.LOT_HIGH
	var back := plan.end.y if north else plan.position.y
	return ok and absf(back - FacadeAnchors.face(block.x, block.y, lot, false)) < EPS


## Entre el local y su bordillo no hay ningún mueble sólido, ni comparte cara con un portal.
func _is_clear(plan: Rect2, block: Vector2i) -> bool:
	var center := CityConfig.block_center(block.x, block.y)
	var side := signf(plan.get_center().y)
	for piece: Dictionary in load("res://scripts/world/block_furniture.gd").call("pieces", block.x, block.y):
		var local: Vector3 = piece["pos"] - center
		var reach: float = piece["size"].x * 0.5
		if piece["solid"] and local.z * side > 0.0 and local.x + reach > plan.position.x \
				and local.x - reach < plan.end.x:
			return false
	return side > 0.0 or not Economy.has_access(block.x, block.y)


## El núcleo no cambia: sus locales van primero en su grupo y ofrecen su puerta.
func _check_core() -> void:
	mount("Store247")
	var first := true
	for spec: Array in [["Store247", &"store_247"], ["ModGarage", &"mod_garage"],
			["PawnShop", &"pawn_shop"], ["Safehouse", &"safehouse"]]:
		var local: Node3D = _world.get_node(NodePath(spec[0]))
		first = first and _tree.get_first_node_in_group(spec[1]) == local \
			and prompt_at(local.call("door_position") + Vector3.UP).contains(PROMPTS[spec[0]][0])
	_check.call(first, "hito 4c: los locales del núcleo siguen en su sitio y ofrecen su puerta")
	var spray := _tree.get_nodes_in_group(&"pay_n_spray")
	_check.call(spray.size() == 1 and spray[0] == _district.get("pay_n_spray"),
		"hito 4c: el Pay 'n' Spray del HUD y del radar sigue siendo el del núcleo")


## El temporizador del juego suelta por su cuenta lo que queda lejos del jugador.
func _check_timer() -> void:
	var mounted := mount("ATM") != null and spawner.get_child_count() == 2
	await _wait_until(func() -> bool: return spawner.get_child_count() == 1)
	_check.call(mounted and spawner.get_child_count() == 1, "hito 4c: el temporizador suelta solo el local que el jugador deja lejos")
