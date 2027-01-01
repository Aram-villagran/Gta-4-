extends Node
## Verificación de la vida de banqueta del Hito 5 en el juego vivo: figurantes
## repartidos por barrio, en su sitio y mirando a donde toca, reacciones y globos
## de diálogo por las señales reales. Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const Spots := preload("res://scripts/pedestrian/npc_social_spots.gd")
const Solver := preload("res://scripts/pedestrian/npc_bark_solver.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Steps := preload("res://tools/h5_npc_life_cases.gd")
const NAMES: Array[StringName] = [&"centro", &"residencial", &"industrial", &"puerto"]
const PLACES := {&"el_paso": Vector3(10, 1.1, -5400), &"juarez": Vector3(10, 1.1, -3400),
	&"chihuahua": Vector3(16, 1.1, 5440)}
const LONG_LINE := 46

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _started := false
var _traffic := TrafficFreeze.new()
var _life: Node = null
var _timer: Timer = null
var _player: Node3D = null
var _ids: Array[int] = []


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if not _started: _run()


func _run() -> void:
	_started = true
	_check_lines()
	_check_table()
	_life = _district.get_node_or_null("Slice7World/NpcStreetLife")
	_check.call(_life != null, "h5 npcs: el mundo monta la vida de banqueta")
	if _life != null:
		_setup()
		var home := _player.global_position
		_check_pool()
		for zone: StringName in PLACES:
			await _check_zone(zone)
		_timer.stop()
		_traffic.freeze(_tree)  # los coches nacidos en el recorrido atropellan transeúntes y espantan al figurante
		await Steps.new().run(_life, _player, _check)
		_check.call(_tree.get_nodes_in_group(&"npc_figurants").map(func(n): return n.get_instance_id()) == _ids
			and _near_crews().size() == 6, "h5 npcs: tras todo, los mismos 12 figurantes vuelven a sus puestos")
		_player.global_position = home
		_player.set_physics_process(true)
		_timer.start()
		_traffic.thaw()
	_done = true


func _setup() -> void:
	_player = _tree.get_first_node_in_group("player")
	for node in _life.get_children():
		_timer = node if node is Timer else _timer
	if _player.is_dead():
		_player._respawn()
	_tree.root.get_node("WantedManager").clear_wanted()
	_player.set_physics_process(false)
	_traffic.freeze(_tree)

func _check_lines() -> void:
	var valid := true
	var seen := {}
	var lines := {}
	for event: int in Solver.Event.values():
		for ride: int in Solver.Ride.values():
			for zone in NAMES:
				var last := ""
				for turn in 8:
					var line := Solver.pick(zone, ride, event, turn, last)
					valid = valid and line != "" and line != last and line.length() <= LONG_LINE \
						and not line.contains("★") and line == Solver.pick(zone, ride, event, turn, last)
					seen[line] = true
					last = line
	_check.call(valid, "h5 npcs: toda combinación da una frase corta, estable y distinta de la anterior")
	for turn in 3:
		for ride in [Solver.Ride.SPORT, Solver.Ride.CARGO]:
			for zone in NAMES:
				lines[Solver.pick(zone, ride, Solver.Event.CRASH, turn, "")] = true
	_check.call(lines.size() == 10 and seen.size() == 60,
		"h5 npcs: barrio, vehículo y suceso cambian la frase (%d y %d)" % [lines.size(), seen.size()])


func _check_table() -> void:
	var inside := true
	var shops := {true: 0, false: 0}
	for z in range(int(CorridorMap.Z_NORTH), int(CorridorMap.Z_SOUTH), 200):
		var here := Vector3(0.0, 0.0, z)
		var spots := Spots.around(here, [])
		inside = inside and str(spots) == str(Spots.around(here, []))
		for spot in spots:
			inside = inside and CityConfig.inside_map(spot["at"]) and not CityConfig.over_water(spot["at"], 0.0)
			if spot["kind"] == Spots.Kind.MECHANIC:
				shops[CityConfig.neighborhood_at(spot["at"]) == &"juarez"] += 1
	_check.call(inside, "h5 npcs: los puntos son estables y caen dentro del mapa, nunca en el agua")
	_check.call(shops[true] > 0 and shops[false] == 0, "h5 npcs: la revisión mecánica solo sale en Juárez")


func _check_pool() -> void:
	var dressed := true
	var apart := true
	for npc: Node3D in _tree.get_nodes_in_group(&"npc_figurants"):
		_ids.append(npc.get_instance_id())
		var clothes := npc.get_node("Visual").find_child("StreetClothes", true, false) as MeshInstance3D
		dressed = dressed and clothes != null and clothes.mesh.get_surface_count() > 0 and clothes.skin != null \
			and clothes.has_meta(&"outfit")
		apart = apart and not npc.is_in_group(&"pedestrians")
	_check.call(_ids.size() == 12 and dressed, "h5 npcs: 12 figurantes vestidos con su conjunto")
	_check.call(apart, "h5 npcs: no cuentan como población de peatones ni los mueve el SimDirector")


## El jugador llega a un barrio y el propio Timer del módulo reparte las parejas.
func _check_zone(zone: StringName) -> void:
	var expected: Array = [Spots.Kind.MECHANIC] if zone == &"juarez" else [Spots.Kind.CHAT]
	_player.global_position = PLACES[zone]
	var crews: Array = []
	for _i in 300:
		await _tree.physics_frame
		crews = _near_crews()
		if crews.size() < 6: continue
		if expected.all(func(kind): return crews.any(func(crew): return crew.spot["kind"] == kind)): break
	for _i in 30: await _tree.physics_frame
	var problems := []
	var kinds := {}
	for crew in crews:
		kinds[crew.spot["kind"]] = true
		for i in 2:
			var fault := _fault(crew, i)
			if fault != "": problems.append("%s en %s" % [fault, crew.members[i].global_position])
	_check.call(crews.size() == 6 and problems.is_empty(),
		"h5 npcs: 6 parejas en banqueta libre y de frente a lo suyo en %s %s" % [zone, problems])
	_check.call(kinds.has_all(expected), "h5 npcs: escenas propias de %s (%s)" % [zone, kinds.keys()])


func _near_crews() -> Array:
	return _life.call("crews").filter(func(crew): return crew.members[0].posed and crew.members[1].posed \
		and crew.at.distance_to(_player.global_position) < 130.0)


## Qué está mal en un figurante puesto, o "".
func _fault(crew, index: int) -> String:
	var npc: CharacterBody3D = crew.members[index]
	var feet := npc.global_position - Vector3.UP * 0.9
	var space := npc.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.6, feet + Vector3.DOWN, 1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or absf(hit["position"].y - CityConfig.SIDEWALK_HEIGHT) > 0.05 or absf(feet.y - hit["position"].y) > 0.1:
		return "sin banqueta"
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 0.35
	query.transform.origin = npc.global_position
	query.collision_mask = 1
	if not space.intersect_shape(query, 1).is_empty():
		return "dentro de algo"
	var to := _subject(crew, index) - npc.global_position
	to.y = 0.0
	return "" if (-npc.global_basis.z).dot(to.normalized()) > 0.9 else "de espaldas"


## Lo que debe mirar: su pareja, la calle de la parada, el puesto o el motor.
func _subject(crew, index: int) -> Vector3:
	var npc: Node3D = crew.members[index]
	match crew.spot["kind"]:
		Spots.Kind.CHAT: return crew.members[1 - index].global_position
		Spots.Kind.MECHANIC: return crew.engine.global_position
		Spots.Kind.STOP: return _street(npc)
	return _closest(npc).global_position


## Punto de calzada más cercano: por debajo de la banqueta, medido en la física.
func _street(npc: Node3D) -> Vector3:
	var space := npc.get_world_3d().direct_space_state
	for distance in range(1, 10):
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var at := npc.global_position + way * distance
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 3.0, 1))
			if not hit.is_empty() and hit["position"].y < CityConfig.SIDEWALK_HEIGHT - 0.05:
				return at
	return npc.global_position


## Puesto de comida más cercano.
func _closest(npc: Node3D) -> Node3D:
	var best: Node3D = null
	for node: Node3D in _tree.get_nodes_in_group(&"interactables"):
		var wanted := node.name.begins_with("HotDogCart") or node.name == &"SnackStall"
		if wanted and (best == null or npc.global_position.distance_to(node.global_position)
				< npc.global_position.distance_to(best.global_position)):
			best = node
	return best
