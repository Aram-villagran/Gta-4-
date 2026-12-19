extends RefCounted
## [42w] Plazas urbanas y fiesta en la piscina montadas en el mundo: delega en las
## pruebas aisladas ([42u] y [42p]) y comprueba el montaje de Slice7World (anclas,
## lotes de RenderOpt, marcas de radar y layout de la fiesta sin doble desplazamiento).
## Se cargan en ejecución: con -s el runner compila antes de registrar los autoloads
## y las plazas usan GlobalMoney, así que un preload las dejaría sin script.
const URBAN_TEST := "res://tools/slice8_urban_plazas.gd"
const POOL_TEST := "res://tools/slice8_pool_party.gd"
const CityConfig := preload("res://scripts/world/city_config.gd")
## [42x] Margen mínimo (m) entre un local y el bordillo de cualquier calzada.
const CURB_MARGIN := 1.5

## [nombre en Slice7World, ancla esperada, nombre de su marca en el radar]
const MOUNTED := [
	["MarketPlaza", Vector3(-31.0, 0.18, -42.0), "Mercado Norte"],
	["FountainPlaza", Vector3(19.0, 0.18, 58.0), "Plaza Sur"],
	["CheckpointPlaza", Vector3(83.5, 0.18, -56.5), "Retén Noreste"],
	["PoolParty", Vector3(312.0, 0.4, 0.0), "Pool Party SFW"],
]

var _tree: SceneTree = null
var _player = null
var _check: Callable = Callable()


func setup(tree: SceneTree, player, _weapons, check_cb: Callable) -> void:
	_tree = tree; _player = player; _check = check_cb


func steps() -> Array:
	return [[isolated_step, 0.2], [world_step, 0.1], [layout_step, 0.1]]


## Las pruebas aisladas montan y liberan sus propias instancias de forma síncrona.
func isolated_step() -> void:
	load(URBAN_TEST).run(_check)
	load(POOL_TEST).run(_check)


func world_step() -> void:
	var world: Node = _tree.root.find_child("Slice7World", true, false)
	_check.call(world != null, "[42w] Slice7World montado en el distrito")
	if world == null:
		return
	for spec in MOUNTED:
		_check_mounted(world.get_node_or_null(spec[0]), spec[0], spec[1], spec[2])
	var zone: Node3D = world.get_node_or_null("PoolParty")
	if zone == null:
		return
	var layout: Node3D = zone.layout()
	_check.call(layout != null and layout.global_position.distance_to(zone.global_position) < 0.01,
		"[42w] el layout de la fiesta coincide con su zona (sin doble ancla)")
	var stall: Node3D = zone.bar_stall()
	_check.call(stall != null and stall.is_in_group(&"interactables")
		and stall.global_position.distance_to(zone.global_position) < 30.0,
		"[42w] la barra de la fiesta es interactuable y está junto a la piscina")
	if _player != null and _player.global_position.distance_to(zone.global_position) > 120.0:
		zone.update_activation(_player.global_position)
		_check.call(not zone.is_awake(), "[42w] la fiesta duerme con el jugador lejos (sin coste en el centro)")


func _check_mounted(node: Node3D, label: String, anchor: Vector3, marker: String) -> void:
	_check.call(node != null, "[42w] %s instanciada en el mundo" % label)
	if node == null:
		return
	_check.call(node.global_position.distance_to(anchor) < 0.01, "[42w] %s en su ancla %s" % [label, anchor])
	var root: Node = node.layout() if node.has_method(&"layout") else node
	var batches := root.find_children("*", "MultiMeshInstance3D", true, false).size()
	_check.call(root.has_meta(&"render_optimized") and batches > 0,
		"[42w] %s pasa por RenderOpt.optimize_world (%d lotes)" % [label, batches])
	# El radar dibuja cada nodo de "map_markers" en su global_position con su "map_color".
	var flat := Vector2(node.global_position.x - anchor.x, node.global_position.z - anchor.z)
	_check.call(node.is_in_group(&"map_markers") and node.get_meta(&"map_color", null) is Color
		and node.get_meta(&"map_label", "") == marker and flat.length() < 0.01,
		"[42w] marca de minimapa «%s» en (%.1f, %.1f)" % [marker, anchor.x, anchor.z])


## [42x] Mobiliario integrado (parabuses y paseo del muelle) y locales sin solapes.
func layout_step() -> void:
	var world: Node = _tree.root.find_child("Slice7World", true, false)
	if world == null:
		_check.call(false, "[42x] Slice7World montado para revisar el trazado")
		return
	var shelters: Node = world.get_node_or_null("TransitShelters")
	var stops: Array = _tree.get_nodes_in_group(&"transit_shelter")
	_check.call(shelters != null and shelters.is_in_group(&"transit_shelters") and stops.size() == 6,
		"[42x] TransitShelters en escena con sus 6 parabuses (%d)" % stops.size())
	var store := _plan(world.get_node_or_null("Store247"))
	var clear := 0
	for stop in stops:
		if not _plan(stop).intersects(store):
			clear += 1
	_check.call(stops.size() == 6 and clear == 6, "[42x] ningún parabús pisa el 24/7")
	var boardwalk: Node = world.get_node_or_null("HarborBoardwalk")
	var cargo: Node = boardwalk.get_node_or_null("CargoCollision") if boardwalk != null else null
	_check.call(cargo != null and cargo.get_child_count() == 3, "[42x] HarborBoardwalk en escena con sus 3 contenedores sólidos")
	if boardwalk != null:
		var deck := _plan(boardwalk)
		var party := _plan(world.get_node_or_null("PoolParty"))
		var stray := 0
		for mesh in boardwalk.find_children("*", "MeshInstance3D", true, false):
			if _plan(mesh).intersects(party):
				stray += 1
		_check.call(deck.position.x >= 296.0 and deck.end.x <= 330.0 and stray == 0,
			"[42x] el paseo queda sobre el muelle (x %.1f..%.1f) y fuera de Pool Party" % [deck.position.x, deck.end.x])
	var props: Node = world.get_node_or_null("StreetProps")
	var loose := 0
	for prop in props.get_children() if props != null else []:
		if _on_street(_plan(prop)):
			loose += 1
	_check.call(props != null and props.get_child_count() > 0 and loose == 0,
		"[42x] StreetProps en escena con %d piezas fuera de la calzada" % (props.get_child_count() if props != null else 0))
	var roofs: Node = world.get_node_or_null("RooftopDetails")
	var tops := 0
	var dressed: Array = roofs.find_children("Roof_*", "Node3D", false, false) if roofs != null else []
	for roof in dressed:
		var size: Vector3 = roof.get_meta(&"roof_size", Vector3.ZERO)
		if roof.get_child_count() >= 2 and roof.global_position.y > 15.0 and size.y >= 15.0:
			tops += 1
	_check.call(not dressed.is_empty() and tops == dressed.size(),
		"[42x] RooftopDetails en escena con %d azoteas vestidas" % tops)
	var neon: Node = world.get_node_or_null("StreetNeonSigns")
	var neon_labels := neon.find_children("*", "Label3D", false, false).size() if neon != null else 0
	_check.call(neon != null and neon_labels == 24 and neon.get_node_or_null("Frames") != null,
		"[42x] StreetNeonSigns en escena con sus 24 letreros (%d)" % neon_labels)
	var spray := _plan(_tree.root.find_child("PayNSpray", true, false))
	for label in ["GunStore", "Safehouse"]:
		var box := _plan(world.get_node_or_null(label))
		_check.call(box.has_volume() and not _on_street(box), "[42x] %s dentro de su manzana a ≥ %.1f m de la calzada" % [label, CURB_MARGIN])
		_check.call(box.has_volume() and not box.intersects(spray), "[42x] %s no solapa Pay 'n' Spray" % label)


## Planta (AABB global) de la geometría visible de un nodo; vacía si no existe.
func _plan(node: Node) -> AABB:
	var out := AABB()
	if node == null:
		return out
	var parts := node.find_children("*", "GeometryInstance3D", true, false)
	if node is GeometryInstance3D:
		parts.append(node)
	var first := true
	for part in parts:
		if part is MultiMeshInstance3D or part is GPUParticles3D or part is Label3D:
			continue
		var box: AABB = part.global_transform * part.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## Cierto si la planta entra en alguna calzada ensanchada con el margen de bordillo.
func _on_street(box: AABB) -> bool:
	var half := CityConfig.STREET_WIDTH * 0.5 + CURB_MARGIN
	for x in CityConfig.streets_x():
		if box.position.x < x + half and box.end.x > x - half:
			return true
	for z in CityConfig.streets_z():
		if box.position.z < z + half and box.end.z > z - half:
			return true
	return false
