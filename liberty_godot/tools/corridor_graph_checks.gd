extends SceneTree
## Comprueba el grafo de calles del corredor: conexión de punta a punta, índice
## espacial contra fuerza bruta y consultas del mundo que dependen de él.
## Uso: godot --headless --path liberty_godot --script res://tools/corridor_graph_checks.gd

const RoadGraph := preload("res://scripts/world/road_graph.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const SAMPLES := 400

var _failures := 0


func _initialize() -> void:
	var astar := RoadGraph.graph()
	print("nodos %d" % astar.get_point_count())
	_check_reach(astar)
	_check_bridges(astar)
	_check_index(astar)
	_check_world()
	print("RESULTADO: %d fallos" % _failures)
	quit(mini(_failures, 1))


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FALLO: " + text)


func _check_reach(astar: AStar3D) -> void:
	var ids := astar.get_point_ids()
	var root := astar.get_closest_point(Vector3(0.0, 0.5, 5200.0))
	var lost := 0
	for id in ids:
		if astar.get_id_path(root, id).is_empty():
			lost += 1
			if lost < 6:
				print("aislado ", astar.get_point_position(id))
	_check(lost == 0, "%d nodos sin camino desde Chihuahua" % lost)
	var path := RoadGraph.route(Vector3(0, 0.5, 5300), Vector3(0, 0.5, -6500))
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i - 1])
	print("ruta %d puntos, %.0f m" % [path.size(), length])
	_check(length > 11000.0 and length < 13500.0, "largo de la ruta %.0f" % length)


func _check_bridges(astar: AStar3D) -> void:
	for x in [0.0, 200.0]:
		var south := astar.get_closest_point(Vector3(x, 0.5, -4690.0))
		var north := astar.get_closest_point(Vector3(x, 0.5, -4830.0))
		var ids := astar.get_id_path(south, north)
		var straight := not ids.is_empty()
		for id in ids:
			straight = straight and absf(astar.get_point_position(id).x - x) < 1.0
		_check(straight, "puente en x=%.0f sin paso directo" % x)


func _check_index(astar: AStar3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids := astar.get_point_ids()
	var bad_near := 0
	var bad_ring := 0
	for i in SAMPLES:
		var at := Vector3(rng.randf_range(-900, 900), 0.5, rng.randf_range(-7300, 6800))
		var found: Array[int] = RoadGraphIndex.nearest(astar, at, 3)
		var all: Array[float] = []
		var ring := 0
		for id in ids:
			var d := astar.get_point_position(id).distance_to(at)
			all.append(d)
			ring += int(d >= 65.0 and d <= 120.0)
		all.sort()
		for k in 3:
			if absf(astar.get_point_position(found[k]).distance_to(at) - all[k]) > 0.01:
				bad_near += 1
				break
		bad_ring += int(RoadGraphIndex.ring_crossings(astar, at, 65.0, 120.0).size() != ring)
	_check(bad_near == 0, "nearest difiere en %d de %d" % [bad_near, SAMPLES])
	_check(bad_ring == 0, "ring_crossings difiere en %d de %d" % [bad_ring, SAMPLES])
	_check(RoadGraphIndex.nearest(astar, Vector3(0, -200, 5300), 1).size() == 1, "nearest bajo tierra")


func _check_world() -> void:
	_check(RoadGraph.is_junction(Vector3(0, 0.5, 5500)), "cruce de Chihuahua")
	_check(not RoadGraph.is_junction(Vector3(0, 0.5, 1000)), "la carretera no es cruce")
	_check(CityConfig.over_water(Vector3(100, 0, -4760)), "Río Bravo")
	_check(not CityConfig.over_water(Vector3(0, 0, -4760)), "tablero del puente")
	_check(CityConfig.neighborhood_at(Vector3(0, 0, 5400)) == &"chihuahua", "sector Chihuahua")
	_check(CityConfig.neighborhood_at(Vector3(0, 0, -5500)) == &"el_paso", "sector El Paso")
	_check(not CityConfig.inside_map(Vector3(900, 0, 0)), "fuera del corredor")
	_check(CityConfig.on_street(Vector3(5, 0, 1000)), "calzada de la 45")
