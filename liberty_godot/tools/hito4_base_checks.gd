extends Node
## Verificación determinista de la base del Hito 4: regla única de distritos,
## peatones en toda la ciudad, cruces por anillo y marcas viales del núcleo.
## Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const NpcVariety := preload("res://scripts/world/npc_variety_solver.gd")
const PedestrianNav := preload("res://scripts/pedestrian/pedestrian_nav.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")
const TrafficRespawn := preload("res://scripts/traffic/traffic_respawn.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const PEDESTRIAN_PATH := "res://scenes/pedestrian/pedestrian.tscn"
const DISTRICT_PATH := "res://scripts/world/district_builder.gd"
const REACH := 135.0
const PICKS := 200
const NORTH := Vector3(20.0, 1.0, -420.0)
const WEST := Vector3(-430.0, 1.0, 30.0)
const SOUTH := Vector3(-60.0, 1.0, 400.0)
const DOCK := Vector3(300.0, 1.0, 40.0)
const CROSS_MARGIN := 10.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _done := false
var _traffic := TrafficFreeze.new()


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	_traffic.freeze(_tree)
	_check_districts()
	_check_wander_blocks()
	_check_recycled_pedestrian()
	_check_rings()
	_check_blockade()
	_check_lane_markings()
	_traffic.thaw()


func _check_districts() -> void:
	var same := true
	var counts := [0, 0, 0, 0]
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			var index := Economy.district_of(col, row)
			counts[index] += 1
			same = same and CityConfig.neighborhood(col, row) == NpcVariety.district_name(index)
	_check.call(same, "hito 4: neighborhood() y district_of() coinciden en las 400 manzanas")
	_check.call(counts == [90, 135, 75, 100], "hito 4: reparto de manzanas por distrito %s" % [counts])
	var edges := {
		Vector2i(6, 5): &"centro", Vector2i(-3, -3): &"centro",
		Vector2i(-4, 5): &"residencial", Vector2i(6, -4): &"residencial",
		Vector2i(6, 6): &"industrial", Vector2i(-8, 6): &"industrial",
		Vector2i(7, 6): &"puerto", Vector2i(7, -9): &"puerto"}
	var exact := true
	for block: Vector2i in edges:
		exact = exact and CityConfig.neighborhood(block.x, block.y) == edges[block]
	_check.call(exact, "hito 4: los bordes entre distritos caen en su manzana exacta")
	var located := true
	for x in range(-700, 701, 35):
		for z in range(-700, 701, 35):
			var here := CityConfig.neighborhood_at(Vector3(x, 0.0, z))
			located = located and here == NpcVariety.district_name(Economy.district_at(x, z))
	_check.call(located, "hito 4: el distrito de una posición es el mismo por ambas vías")


## ¿Todos los sorteos caen a tiro, en tierra y dentro de la ciudad?
func _picks_valid(player_pos: Vector3) -> bool:
	for _i in PICKS:
		var center := PedestrianNav.pick_center_near(player_pos, REACH)
		if center == Vector3.INF or not CityConfig.inside_map(center):
			return false
		var block := CityConfig.chunk_at(center)
		var dist := center.distance_to(player_pos)
		if CityConfig.is_harbor(block.x, block.y) or dist > REACH \
				or dist < PedestrianNav.RECYCLE_MIN_DISTANCE:
			return false
	return true


func _check_wander_blocks() -> void:
	_check.call(_picks_valid(NORTH), "hito 4: manzanas peatonales válidas en Residencial norte")
	_check.call(_picks_valid(WEST), "hito 4: manzanas peatonales válidas en Residencial oeste")
	_check.call(_picks_valid(SOUTH), "hito 4: manzanas peatonales válidas en Industrial sur")
	_check.call(_picks_valid(DOCK), "hito 4: junto al muelle ningún peatón va a la bahía")
	_check.call(PedestrianNav.pick_center_near(Vector3(0.0, -200.0, 0.0), REACH) == Vector3.INF,
		"hito 4: con el jugador en un interior no se recoloca a nadie")


## Peatón real nacido en el Centro y reciclado con el jugador en Industrial.
func _check_recycled_pedestrian() -> void:
	var player := Node3D.new()
	_tree.root.add_child(player)
	player.global_position = SOUTH
	var ped := (load(PEDESTRIAN_PATH) as PackedScene).instantiate() as Node3D
	ped.set_meta(&"npc_seed", 4)
	ped.position = Vector3(-25.0, 1.0, 0.0)
	_tree.root.add_child(ped)
	ped.set_physics_process(false)
	ped.set("_player_ref", player)
	var born: StringName = ped.get_meta(&"npc_district")
	ped.call("_recycle")
	_check.call(born == &"centro" and ped.get_meta(&"npc_district") == &"industrial"
		and ped.global_position.distance_to(SOUTH) <= REACH + PedestrianNav.SPAWN_RADIUS + 1.0,
		"hito 4: el peatón reciclado aparece cerca del jugador con el barrio nuevo")
	var role := NpcVariety.solve_role(CityConfig.SEED, 4, Economy.LOW)
	var pace := NpcVariety.solve_walk_speed(CityConfig.SEED, 4, role)
	_check.call(int(ped.get_meta(&"npc_role")) == role
		and is_equal_approx(float(ped.get("_walk_speed")), NpcAppearance.PACE_SCALE * pace),
		"hito 4: el peatón reciclado toma el oficio y el paso de su distrito")
	ped.free()
	player.free()


## ¿El anillo indexado da los mismos cruces y orden que el barrido completo?
func _ring_matches(min_r: float, max_r: float) -> bool:
	for x in range(-560, 561, 37):
		for z in range(-560, 561, 41):
			var center := Vector3(x, 1.0, z)
			var expected: Array[Vector3] = []
			for point in RoadGraph.crossings():
				var dist := Vector2(point.x - center.x, point.z - center.z).length()
				if dist >= min_r and dist <= max_r:
					expected.append(point)
			if RoadGraphIndex.ring_crossings(RoadGraph.graph(), center, min_r, max_r) != expected:
				return false
	return true


func _check_rings() -> void:
	_check.call(_ring_matches(TrafficRespawn.RECYCLE_MIN_DISTANCE, TrafficRespawn.RECYCLE_MAX_DISTANCE),
		"hito 4: ring_crossings 120-180 m equivale al barrido de todos los cruces")
	_check.call(_ring_matches(RoadGraph.BLOCKADE_MIN, RoadGraph.BLOCKADE_MAX),
		"hito 4: ring_crossings 65-95 m equivale al barrido de todos los cruces")
	var allowed := true
	for site: Vector3 in [NORTH, WEST, SOUTH, DOCK, Vector3.ZERO]:
		var spots := TrafficRespawn._recycle_candidates(site, Vector3.ZERO, false, site)
		allowed = allowed and not spots.is_empty()
		for spot in spots:
			allowed = allowed and TrafficRespawn.recycle_spawn_allowed(
				Vector3(spot.x, spot.y, spot.z), site, Vector3.ZERO, false)
	_check.call(allowed, "hito 4: el tráfico recicla en 120-180 m en todos los distritos")


## Bloqueo por barrido completo: la referencia previa al índice.
func _blockade_reference(from: Vector3, direction: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_score := INF
	for point in RoadGraph.crossings():
		var offset := Vector3(point.x - from.x, 0.0, point.z - from.z)
		var ahead := offset.dot(direction)
		if ahead < RoadGraph.BLOCKADE_MIN or ahead > RoadGraph.BLOCKADE_MAX:
			continue
		var score := (offset - direction * ahead).length() * 2.0 + absf(ahead - RoadGraph.BLOCKADE_IDEAL)
		if score < best_score:
			best_score = score
			best = point
	if best == Vector3.INF:
		return RoadGraph.nearest_crossing(from + direction * RoadGraph.BLOCKADE_IDEAL)
	return best


func _check_blockade() -> void:
	var same := true
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		for x in range(-350, 151, 23):
			for z in range(-300, 301, 29):
				var from := Vector3(x, 1.0, z)
				same = same and RoadGraph.blockade_point(from, direction) == _blockade_reference(from, direction)
	_check.call(same, "hito 4: el bloqueo policial elige el mismo cruce que el barrido completo")


func _check_lane_markings() -> void:
	var builder: Node = load(DISTRICT_PATH).new()
	var marks: Array[Transform3D] = builder.call("_lane_transforms")
	builder.free()
	var clear := true
	var spans := {}
	for mark in marks:
		var east_west := absf(mark.basis.z.x) > 0.5
		var along := mark.origin.x - CityConfig.STREET_X0 if east_west else mark.origin.z - CityConfig.STREET_Z0
		clear = clear and absf(along - roundf(along / CityConfig.PITCH) * CityConfig.PITCH) >= CROSS_MARGIN
		if east_west:
			spans[int(along / CityConfig.PITCH)] = true
	_check.call(clear and spans.size() == 4,
		"hito 4: las líneas del núcleo respetan bocacalles y cubren x = ±25 y ±75")
