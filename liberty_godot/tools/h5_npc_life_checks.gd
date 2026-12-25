extends Node
## Verificación de la vida de banqueta del Hito 5 en el juego vivo: figurantes
## repartidos por barrio, en su sitio y mirando a donde toca, reacciones y globos
## de diálogo por las señales reales. Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Spots := preload("res://scripts/pedestrian/npc_social_spots.gd")
const Solver := preload("res://scripts/pedestrian/npc_bark_solver.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Steps := preload("res://tools/h5_npc_life_cases.gd")
const NAMES: Array[StringName] = [&"centro", &"residencial", &"industrial", &"puerto"]
const PLACES := {&"residencial": Vector3(-375, 1.1, 17), &"industrial": Vector3(-25, 1.1, 318),
	&"puerto": Vector3(275, 1.1, 117), &"centro": Vector3(10, 1.1, 16)}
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
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1, 5):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1, 5):
			var spots := Spots.around(Vector2i(col, row), [])
			inside = inside and str(spots) == str(Spots.around(Vector2i(col, row), []))
			for spot in spots:
				var block := CityConfig.chunk_at(spot["at"])
				var local: Vector3 = spot["at"] - CityConfig.block_center(block.x, block.y)
				inside = inside and maxf(absf(local.x), absf(local.z)) < CityConfig.BLOCK_SIZE * 0.5 \
					and not CityConfig.is_harbor(block.x, block.y)
				if spot["kind"] == Spots.Kind.MECHANIC:
					shops[CityConfig.neighborhood(block.x, block.y) == &"industrial"] += 1
	_check.call(inside, "h5 npcs: los puntos son estables y caen dentro de su manzana, nunca en la bahía")
	_check.call(shops[true] > 0 and shops[false] == 0, "h5 npcs: la revisión mecánica solo sale en Industrial")


func _check_pool() -> void:
	var dressed := true
	var apart := true
	for npc: Node3D in _tree.get_nodes_in_group(&"npc_figurants"):
		_ids.append(npc.get_instance_id())
		var clothes := npc.get_node("Visual").find_child("StreetClothes", true, false) as MeshInstance3D
		dressed = dressed and clothes != null and clothes.mesh.get_surface_count() == 4 and clothes.skin != null
		apart = apart and not npc.is_in_group(&"pedestrians")
	_check.call(_ids.size() == 12 and dressed, "h5 npcs: 12 figurantes con camiseta, pantalón, calzado y pelo")
	_check.call(apart, "h5 npcs: no cuentan como población de peatones ni los mueve el SimDirector")


## El jugador llega a un barrio y el propio Timer del módulo reparte las parejas.
func _check_zone(zone: StringName) -> void:
	var expected: Array = {&"centro": [Spots.Kind.STOP, Spots.Kind.EAT],
		&"industrial": [Spots.Kind.MECHANIC]}.get(zone, [Spots.Kind.CHAT])
	# En el centro algo tapa el carrito durante el primer reparto: al quitarse, alguien debe ocuparlo.
	var wall := _wall(Vector3(25.85, 1.0, 17.4)) if zone == &"centro" else null
	_player.global_position = PLACES[zone]
	var crews: Array = []
	for _i in 300:
		await _tree.physics_frame
		crews = _near_crews()
		if crews.size() < 6: continue
		if wall != null:
			wall.free()
			wall = null
		elif expected.all(func(kind): return crews.any(func(crew): return crew.spot["kind"] == kind)): break
	if wall != null: wall.free()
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


func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	wall.add_child(box)
	_life.add_child(wall)
	wall.global_position = at
	return wall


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
	var block := CityConfig.chunk_at(feet)
	var local := feet - CityConfig.block_center(block.x, block.y)
	if maxf(absf(local.x), absf(local.z)) > CityConfig.BLOCK_SIZE * 0.5 - 0.3:
		return "en el bordillo"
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
		Spots.Kind.STOP: return npc.global_position + _closest(npc, &"transit_shelter").global_basis.z
	return _closest(npc, &"interactables").global_position


## Parada o puesto de comida más cercano.
func _closest(npc: Node3D, group: StringName) -> Node3D:
	var best: Node3D = null
	for node: Node3D in _tree.get_nodes_in_group(group):
		var wanted := group == &"transit_shelter" or node.name.begins_with("HotDogCart") or node.name == &"SnackStall"
		if wanted and (best == null or npc.global_position.distance_to(node.global_position)
				< npc.global_position.distance_to(best.global_position)):
			best = node
	return best
