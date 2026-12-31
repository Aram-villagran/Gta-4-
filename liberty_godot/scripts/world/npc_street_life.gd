extends Node3D
## Vida cotidiana en la banqueta: un conjunto fijo de figurantes por parejas que
## se reparte por los puntos cercanos al jugador (npc_social_spots.gd). Nadie se
## crea ni se libera en marcha: la pareja más lejana pasa al punto que queda por
## delante cuando ni ella ni el sitio nuevo están a la vista. Todo va por un
## Timer. Los disparos, explosiones y atropellos llegan por señales.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const Spots := preload("res://scripts/pedestrian/npc_social_spots.gd")
const SpotProps := preload("res://scripts/pedestrian/npc_spot_props.gd")
const Figurant := preload("res://scripts/pedestrian/npc_figurant.gd")
const Barks := preload("res://scripts/pedestrian/npc_barks.gd")
const Economy := preload("res://scripts/world/street_economy.gd")
const Market := preload("res://scripts/world/urban_market_plaza.gd")
const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const PED_SCENE := preload("res://scenes/pedestrian/pedestrian.tscn")

const CREWS := 6
const CREW_SIZE := 2
const TICK := 0.5
## Semillas que reparten seis hombres y seis mujeres (NpcAppearance.is_female).
const SEED0 := 7301
const SEED_STEP := 37
## Almacén de los que aún no tienen puesto: bajo la ciudad y ocultos.
const STORE := Vector3(0.0, -60.0, 0.0)
const UNDERGROUND := -20.0
## Más allá de esto (m) una silueta que aparece no se distingue.
const HIDE_RANGE := 90.0
## Se reparte alrededor de un punto por delante de la cámara, y una pareja solo
## se muda si gana al menos BETTER metros.
const AHEAD := 40.0
const BETTER := 30.0
## Ticks que se descarta un punto sin sitio: su manzana puede estar cargándose.
const RETRY := 8
## Un salto así (m por tick) es un teletransporte: durante ARRIVE ticks, mientras
## carga la zona, se coloca a todos sin mirar la vista.
const JUMP := 45.0
const ARRIVE := 6
## Espacio libre alrededor de un locutor, puerta o local ("interactables"), por tipo.
const DOOR_GAP := {Spots.Kind.CHAT: 3.0, Spots.Kind.STOP: 1.5,
	Spots.Kind.EAT: 1.2, Spots.Kind.MECHANIC: 3.0}
const FLOOR_SLACK := 0.06
## Dos parejas no se ponen a menos de esto (m).
const CREW_GAP := 5.0
const DOWN_FEAR := 15.0
## Coche del jugador casi encima de la banqueta: velocidad (m/s) y distancia (m).
const SWERVE_SPEED := 8.0
const SWERVE_GAP := 3.2
## Medio ancho (m) de una pareja: nadie aparece asomando por el borde de la vista.
const HALF_CREW := 1.5


class Crew:
	var members: Array[Figurant] = []
	var engine: StaticBody3D = null
	var spot := {}
	var at := Vector3.INF


var _crews: Array[Crew] = []
var _figurants: Array[Figurant] = []
var _barks: Barks = null
var _spots: Array[Dictionary] = []
var _blocked := {}  # id del punto sin sitio libre -> tick en que se reintenta
var _tick := 0
var _arrived := 0  # tick en que termina la llegada
var _home := Vector2i(1 << 20, 0)
var _last := Vector3.INF
var _ray := PhysicsRayQueryParameters3D.new()
var _probe := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	var body := CapsuleShape3D.new()
	body.radius = 0.4
	body.height = 1.7
	_probe.shape = body
	_probe.collision_mask = 1
	_ray.collision_mask = 1
	for i in CREWS:
		_crews.append(_build_crew(i))
	_barks = Barks.new()
	_barks.name = "Barks"
	add_child(_barks)
	GlobalSignals.shots_fired.connect(_on_shots_fired)
	GlobalSignals.explosion.connect(_on_explosion)
	GlobalSignals.pedestrian_down.connect(_on_pedestrian_down)
	var timer := Timer.new()
	timer.wait_time = TICK
	timer.autostart = true
	timer.timeout.connect(refresh)
	add_child(timer)


func crews() -> Array[Crew]:
	return _crews


func barks() -> Barks:
	return _barks


## Un paso del reparto: como mucho una mudanza, o todas si el jugador saltó.
func refresh() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or player.global_position.y < UNDERGROUND:
		return
	var here := player.global_position
	var home := Vector2i((Vector2(here.x, here.z) / Spots.SPACING).floor())
	if home != _home:
		_home = home
		_spots = Spots.around(here, _stalls())
	_tick += 1
	if here.distance_to(_last) > JUMP:
		_arrived = _tick + ARRIVE
	_last = here
	for crew in _crews:  # nadie sigue platicando solo: si uno se va, el otro también
		if crew.members[0].posed != crew.members[1].posed:
			for npc in crew.members: npc.trigger_panic()
	if _tick < _arrived:
		_blocked.clear()
		for _i in _spots.size():
			_move_one(here, here, null, true)
	else:
		var camera := get_viewport().get_camera_3d()
		var look := camera.global_basis.z if camera != null else Vector3.ZERO
		_move_one(here, here - Vector3(look.x, 0.0, look.z).normalized() * AHEAD, camera, false)
	for npc in _figurants:
		npc.update_lod(npc.global_position.distance_to(here))
	_flee_from_car(player)
	_barks.watch(player, _figurants)


func _build_crew(index: int) -> Crew:
	var crew := Crew.new()
	for i in CREW_SIZE:
		var npc := PED_SCENE.instantiate()
		npc.set_script(Figurant)
		npc.name = "Figurant%d" % (index * CREW_SIZE + i)
		npc.set_meta(&"npc_seed", SEED0 + (index * CREW_SIZE + i) * SEED_STEP)
		npc.position = STORE
		add_child(npc)
		npc.visible = false
		npc.set_physics_process(false)
		crew.members.append(npc)
		_figurants.append(npc)
	crew.engine = SpotProps.engine()
	add_child(crew.engine)
	_place_engine(crew, STORE, false)
	return crew


## Lleva la pareja más lejana al mejor punto libre, si compensa. En la llegada basta con
## acercarse y prueban todas: la que ocupa el sitio puede ser justo la que cabe.
func _move_one(here: Vector3, focus: Vector3, camera: Camera3D, any: bool) -> void:
	var spot := {}
	var gap := INF
	for option in _spots:
		var d: float = focus.distance_to(option["at"])
		if d < gap and int(_blocked.get(option["id"], 0)) <= _tick and not _taken(option["id"]) \
				and (any or _hidden(option["at"], here, camera)):
			spot = option
			gap = d
	var far := func(crew: Crew) -> float:
		return focus.distance_to(crew.spot["at"]) if _settled(crew) else INF
	var movers := _crews.filter(func(crew: Crew) -> bool:
		return far.call(crew) > gap + (0.0 if any else BETTER) and _movable(crew, here, camera, any))
	movers.sort_custom(func(a: Crew, b: Crew) -> bool: return far.call(a) > far.call(b))
	for crew: Crew in movers.slice(0, CREWS if any else 1):
		if _seat(crew, spot, here, camera, any):
			return
	if not movers.is_empty():
		_blocked[spot["id"]] = _tick + RETRY


func _taken(id: int) -> bool:
	for crew in _crews:
		if _settled(crew) and crew.spot["id"] == id:
			return true
	return false


func _settled(crew: Crew) -> bool:
	return crew.members[0].posed and crew.members[1].posed


func _movable(crew: Crew, here: Vector3, camera: Camera3D, any: bool) -> bool:
	for npc in crew.members:
		if not npc.is_idle() or not (any or not npc.visible
				or _hidden(npc.global_position, here, camera)):
			return false
	return any or not crew.engine.visible or _hidden(crew.engine.global_position, here, camera)


func _hidden(at: Vector3, here: Vector3, camera: Camera3D) -> bool:
	var head := at + Vector3.UP
	var side := camera.global_basis.x * HALF_CREW if camera != null else Vector3.ZERO
	return at.distance_to(here) > HIDE_RANGE or not (SimLevels.is_visible(camera, head)
		or SimLevels.is_visible(camera, head - side) or SimLevels.is_visible(camera, head + side))


## Primera colocación fuera de la vista con banqueta firme y sitio para todos.
func _seat(crew: Crew, spot: Dictionary, here: Vector3, camera: Camera3D, any: bool) -> bool:
	var kind: int = spot["kind"]
	for option: Transform3D in spot["options"]:
		if not (any or _hidden(option.origin, here, camera)) or _crowded(option.origin, crew) \
				or not _fits(option, kind):
			continue
		for i in CREW_SIZE:
			var post: Array = Spots.POSTS[kind][i]
			crew.members[i].take_post(option * post[0], option * post[1], post[2])
		_place_engine(crew, option * Spots.ENGINE, kind == Spots.Kind.MECHANIC)
		crew.engine.rotation.y = option.basis.get_euler().y
		crew.spot = spot
		crew.at = option.origin
		return true
	return false


func _crowded(at: Vector3, except: Crew) -> bool:
	for crew in _crews:
		if crew != except and _settled(crew) and crew.at.distance_to(at) < CREW_GAP:
			return true
	return false


func _place_engine(crew: Crew, at: Vector3, used: bool) -> void:
	crew.engine.global_position = at if used else STORE
	crew.engine.visible = used


func _fits(option: Transform3D, kind: int) -> bool:
	for post: Array in Spots.POSTS[kind]:
		if not _free_sidewalk(option * post[0], DOOR_GAP[kind]):
			return false
	return kind != Spots.Kind.MECHANIC or _free_sidewalk(option * Spots.ENGINE, DOOR_GAP[kind])


## ¿Hay banqueta bajo el punto, cabe un cuerpo y no tapa una puerta?
func _free_sidewalk(at: Vector3, door_gap: float) -> bool:
	var space := get_world_3d().direct_space_state
	_ray.from = at + Vector3.UP * 2.0
	_ray.to = at + Vector3.DOWN
	var hit := space.intersect_ray(_ray)
	if hit.is_empty() or absf(hit["position"].y - CorridorMap.CURB) > FLOOR_SLACK:
		return false
	_probe.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
	if not space.intersect_shape(_probe, 1).is_empty():
		return false
	for door: Node3D in get_tree().get_nodes_in_group(&"interactables"):
		if door.name != &"NpcInteraction" and door.global_position.distance_to(at) < door_gap:
			return false
	return true


func _stalls() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(&"interactables"):
		if node is Economy.HotDogCart or node is Market.SnackStall:
			out.append(node)
	return out


func _on_shots_fired(at: Vector3, weapon: int) -> void:
	_scare(at, AcousticOcclusion.shot_radius(weapon))


func _on_explosion(at: Vector3, radius: float, _damage: float) -> void:
	_scare(at, AcousticOcclusion.blast_radius(radius))


func _scare(at: Vector3, radius: float) -> void:
	for npc in _figurants:
		if npc.posed and AcousticOcclusion.ear_hears(npc, at, radius):
			npc.trigger_panic()


func _on_pedestrian_down(_ped, at: Vector3) -> void:
	for npc in _figurants:
		if npc.posed and npc.global_position.distance_to(at) < DOWN_FEAR:
			npc.trigger_panic()


## Se apartan solo del coche que se sube a la banqueta: huir de todo el que pasa
## (12 m en pedestrian_ai.gd) vaciaría cada punto junto a la calle.
func _flee_from_car(player: Node3D) -> void:
	var car := get_tree().get_first_node_in_group(&"player_vehicle") as RigidBody3D
	if car == null or player.get(&"active") == true or car.linear_velocity.length() < SWERVE_SPEED:
		return
	var from := car.global_position
	var to := from + car.linear_velocity * TICK
	for npc in _figurants:
		if npc.posed and npc.global_position.distance_to(
				Geometry3D.get_closest_point_to_segment(npc.global_position, from, to)) < SWERVE_GAP:
			npc.trigger_panic()
