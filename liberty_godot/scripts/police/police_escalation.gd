extends Node3D
## Coordina la escalada policial de 3 a 6 estrellas: puestos de control, perros
## K-9, un helicóptero y un blindado. Se cuelga de la raíz del distrito y no
## lleva transform propio: las unidades se colocan en coordenadas globales.

const RoadblockScript := preload("res://scripts/police/roadblock.gd")
const Reserve := preload("res://scripts/police/police_reserve.gd")
const OfficerDeployer := preload("res://scripts/police/officer_deployer.gd")
const DogScript := preload("res://scripts/police/police_dog.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
const HelicopterScript := preload("res://scripts/police/police_helicopter.gd")
const ArmoredScript := preload("res://scripts/police/armored_truck.gd")

const ROADBLOCK_STARS := 3
const MAX_ROADBLOCKS := 2
const ROADBLOCK_INTERVAL := 10.0
## En carretera se llega a 28 m/s: 80 m no dan tiempo ni de frenar.
const HIGHWAY_AHEAD := 200.0
const MAX_DOGS := 2
const DOG_INTERVAL := 6.0
const DOG_MIN_DISTANCE := 8.0
const DOG_MAX_DISTANCE := 14.0
const HELICOPTER_STARS := 5
const HELICOPTER_HEIGHT := 26.0
const ARMORED_STARS := 6
const ARMORED_DISTANCE := 45.0
const GROUND_RAY_MASK := 1
const FAILED_SPAWN_RETRY := 1.0

var _roadblocks: Array = []
var _dogs: Array = []
var _helicopter = null
var _armored = null
var _roadblock_timer := 0.0
var _dog_timer := 0.0
var _helicopter_timer := 0.0
var _armored_timer := 0.0
var _player = null

## Plantilla fija: dos puestos por país y dos perros.
func _ready() -> void:
	for country in [&"mx", &"tx"]:
		for _i in MAX_ROADBLOCKS:
			var block = RoadblockScript.new()
			block.country = country
			Reserve.add(self, block, country)
	for _i in MAX_DOGS:
		Reserve.add(self, DogScript.new(), &"perro")

func _process(delta: float) -> void:
	update_escalation(delta)

func update_escalation(delta: float = 0.0) -> void:
	if GlobalSignals.is_player_dead:
		return
	var stars := WantedManager.stars
	_roadblock_timer = maxf(_roadblock_timer - delta, 0.0)
	_dog_timer = maxf(_dog_timer - delta, 0.0)
	_helicopter_timer = maxf(_helicopter_timer - delta, 0.0)
	_armored_timer = maxf(_armored_timer - delta, 0.0)
	_prune(_roadblocks)
	_prune(_dogs)

	_update_roadblocks(stars)
	_update_dogs(stars)
	_update_helicopter(stars)
	_update_armored(stars)

func _update_roadblocks(stars: int) -> void:
	if stars < ROADBLOCK_STARS:
		_free_array(_roadblocks)
		_roadblock_timer = 0.0
		return
	if _roadblocks.size() >= MAX_ROADBLOCKS or _roadblock_timer > 0.0:
		return
	if spawn_roadblock_ahead() != null:
		_roadblock_timer = ROADBLOCK_INTERVAL
	else:
		_roadblock_timer = FAILED_SPAWN_RETRY

func _update_dogs(stars: int) -> void:
	if stars < ROADBLOCK_STARS or not GlobalSignals.k9_enabled:
		_free_array(_dogs)
		_dog_timer = 0.0
		return
	if _dogs.size() >= MAX_DOGS or _dog_timer > 0.0:
		return
	if spawn_dog() != null:
		_dog_timer = DOG_INTERVAL
	else:
		_dog_timer = FAILED_SPAWN_RETRY

func _update_helicopter(stars: int) -> void:
	if stars < HELICOPTER_STARS:
		_free_node(_helicopter)
		_helicopter = null
		_helicopter_timer = 0.0
		return
	if is_instance_valid(_helicopter) or _helicopter_timer > 0.0:
		return
	_helicopter = spawn_helicopter()
	if _helicopter == null:
		_helicopter_timer = FAILED_SPAWN_RETRY

func _update_armored(stars: int) -> void:
	if stars < ARMORED_STARS:
		_free_node(_armored)
		_armored = null
		_armored_timer = 0.0
		return
	if is_instance_valid(_armored) or _armored_timer > 0.0:
		return
	_armored = spawn_armored()
	if _armored == null:
		_armored_timer = FAILED_SPAWN_RETRY

func spawn_roadblock_ahead() -> Node:
	var player = _get_player()
	if player == null:
		return null
	var forward := _player_forward(player)
	var center: Vector3 = _block_spot(WantedManager.search_center(), forward)
	var ground = _find_ground_across(center, _side_of(forward))
	if ground == null and player is Node3D:
		center = _block_spot(player.global_position, forward)
		ground = _find_ground_across(center, _side_of(forward))
	if ground == null:
		return null
	var country := OfficerDeployer.country_at(ground.z)
	var roadblock = Reserve.take(self, country)
	if roadblock == null:
		roadblock = RoadblockScript.new()
		roadblock.country = country
		add_child(roadblock)
	roadblock.global_position = ground
	_face_toward(roadblock, WantedManager.search_center())
	roadblock.revive()
	_roadblocks.append(roadblock)
	return roadblock

## En ciudad, un cruce. En carretera o interestatal, el propio carril más lejos.
func _block_spot(from: Vector3, forward: Vector3) -> Vector3:
	var route := LaneRoute.new()
	route.attach(from, forward)
	if route.road_class in [CorridorMap.Road.CARRETERA, CorridorMap.Road.INTERESTATAL]:
		var road := route.road_class
		route.attach(route.lane_point() + route.heading * HIGHWAY_AHEAD, route.heading)
		if route.road_class == road:
			return route.lane_point()
	return RoadGraph.blockade_point(from, forward)

func spawn_helicopter() -> Node:
	var player = _get_player()
	if player == null:
		return null
	var helicopter = HelicopterScript.new()
	helicopter.name = "PoliceHelicopter"
	add_child(helicopter)
	helicopter.global_position = WantedManager.search_center() + Vector3.UP * HELICOPTER_HEIGHT
	_helicopter = helicopter
	return helicopter

func spawn_armored() -> Node:
	var player = _get_player()
	if player == null:
		return null
	var forward := _player_forward(player)
	var center: Vector3 = WantedManager.search_center() + forward * ARMORED_DISTANCE
	var ground = _find_ground_across(center, _side_of(forward))
	if ground == null:
		return null
	var truck = ArmoredScript.new()
	truck.name = "ArmoredTruck"
	add_child(truck)
	# Ligero despegue del suelo para que la suspensión asiente el blindado.
	truck.global_position = ground + Vector3.UP * 1.0
	_face_toward(truck, WantedManager.search_center())
	_armored = truck
	return truck

func spawn_dog() -> Node:
	var player = _get_player()
	if player == null:
		return null
	var ground = _find_dog_ground(WantedManager.search_center())
	if ground == null and player is Node3D: ground = _find_dog_ground(player.global_position)
	if ground == null:
		return null
	var dog = Reserve.take(self, &"perro")
	if dog == null:
		return null
	dog.global_position = ground + Vector3.UP * 0.05
	dog.revive()
	_dogs.append(dog)
	return dog

func roadblock_count() -> int:
	_prune(_roadblocks)
	return _roadblocks.size()

func dog_count() -> int:
	_prune(_dogs)
	return _dogs.size()

func has_helicopter() -> bool:
	return is_instance_valid(_helicopter)

func helicopter() -> Node:
	return _helicopter if is_instance_valid(_helicopter) else null

func armored() -> Node:
	return _armored if is_instance_valid(_armored) else null

func clear_all() -> void:
	# Barrido de hijos por si alguna unidad quedó fuera de las listas.
	for child in get_children():
		if child.is_in_group("roadblocks") or child.is_in_group("police_dogs"):
			_free_node(child)
		elif String(child.name).begins_with("PoliceHelicopter"):
			_free_node(child)
		elif String(child.name).begins_with("ArmoredTruck"):
			_free_node(child)
	_roadblocks.clear()
	_dogs.clear()
	_helicopter = null
	_armored = null
	_roadblock_timer = 0.0
	_dog_timer = 0.0
	_helicopter_timer = 0.0
	_armored_timer = 0.0

func _get_player():
	if is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group("player")
	return _player

func _player_forward(player) -> Vector3:
	if player is Node3D:
		var forward: Vector3 = -player.global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			return forward.normalized()
	return Vector3(0.0, 0.0, -1.0)

func _side_of(forward: Vector3) -> Vector3:
	return Vector3(-forward.z, 0.0, forward.x)

func _face_toward(node: Node3D, point: Vector3) -> void:
	var direction := point - node.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001: return
	# La -Z del nodo mira hacia el punto (convención de Godot).
	node.rotation.y = atan2(-direction.x, -direction.z)

func _find_ground_across(center: Vector3, side: Vector3):
	for step in [-2, -1, 0, 1, 2]:
		var ground = _raycast_ground(center + side * (float(step) * 2.0))
		if ground != null:
			return ground
	return null

func _find_dog_ground(player_position: Vector3):
	for i in 5:
		var angle := randf_range(-PI, PI)
		var distance := randf_range(DOG_MIN_DISTANCE, DOG_MAX_DISTANCE)
		var candidate := player_position \
			+ Vector3(cos(angle), 0.0, sin(angle)) * distance
		var ground = _raycast_ground(candidate)
		if ground != null:
			return ground
	return null

func _raycast_ground(candidate: Vector3):
	var space := get_world_3d().direct_space_state
	var from := Vector3(candidate.x, 30.0, candidate.z)
	var to := Vector3(candidate.x, -5.0, candidate.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, GROUND_RAY_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit.position.y < -1.0 or hit.position.y > 3.0:
		return null
	return hit.position

func _prune(nodes: Array) -> void:
	for i in range(nodes.size() - 1, -1, -1):
		if not is_instance_valid(nodes[i]) or Reserve.is_resting(nodes[i]):
			nodes.remove_at(i)

func _free_array(nodes: Array) -> void:
	for node in nodes:
		_free_node(node)
	nodes.clear()

func _free_node(node) -> void:
	if is_instance_valid(node):
		Reserve.leave(node)
