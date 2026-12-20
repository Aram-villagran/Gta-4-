extends RefCounted
## Recoloca un vehículo de tráfico lejos del jugador para reciclarlo sin
## destruirlo. Se usa desde scripts/traffic/traffic_vehicle.gd.
## Solo coloca el coche en el anillo 120-180 m, fuera del cono frontal si el
## jugador avanza rápido, sobre un carril y con la rotación alineada a la calle.

const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")

## Margen de seguridad alrededor de la lámina del puerto.
const HARBOR_MARGIN := 4.0
## Anillo de reciclado alrededor del jugador: ni encima ni fuera de plano.
const RECYCLE_MIN_DISTANCE := 120.0
const RECYCLE_MAX_DISTANCE := 180.0
## Rapidez (m/s) a partir de la cual el jugador deja un cono frontal protegido.
const PLAYER_FAST_SPEED := 8.0
## Coseno máximo respecto a la marcha del jugador para no aparecer delante.
const FRONT_CONE_DOT := 0.35
## Mitad del tramo entre cruces donde se coloca el coche reciclado.
const RECYCLE_SEGMENT_HALF := 25.0
## Desplazamiento lateral del carril respecto al eje de la calle.
const RECYCLE_LANE_OFFSET := 2.0
## Holgura al filtrar cruces antes de comprobar la distancia exacta al jugador.
const CROSSING_MARGIN := 30.0


static func recycle(vehicle, waypoint: Vector3) -> bool:
	var tree: SceneTree = vehicle.get_tree()
	if tree == null:
		return false
	var player := tree.get_first_node_in_group("player") as Node3D
	if player == null:
		return false
	var flat := _player_velocity(tree, player)
	flat.y = 0.0
	var fast := flat.length() > PLAYER_FAST_SPEED
	var forward := flat.normalized() if fast else Vector3.ZERO
	var space_state: PhysicsDirectSpaceState3D = vehicle.get_world_3d().direct_space_state
	var spawn := _find_recycle_spawn(space_state, waypoint,
		player.global_position, forward, fast)
	if spawn == Vector4.ZERO:
		return false
	_place_vehicle(vehicle, spawn)
	return true


## Velocidad con la que se desplaza el jugador: la de su coche si conduce o la
## suya a pie, para que el cono frontal mire hacia donde avanza de verdad.
static func _player_velocity(tree: SceneTree, player: Node3D) -> Vector3:
	var driven := tree.get_first_node_in_group("player_vehicle") as VehicleBody3D
	if driven != null and is_instance_valid(driven):
		return driven.linear_velocity
	if player is CharacterBody3D:
		return (player as CharacterBody3D).velocity
	return Vector3.ZERO


## Aplica posición, orientación de carril y estado limpio de IA al vehículo.
static func _place_vehicle(vehicle, spawn: Vector4) -> void:
	vehicle.global_position = Vector3(spawn.x, spawn.y, spawn.z)
	vehicle.global_rotation = Vector3(0.0, spawn.w, 0.0)
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle._state = "drive"
	vehicle._panic_timer = 0.0
	vehicle._throttle = 0.0
	vehicle._braking = false
	# Recién recolocado no ha chocado: sin esto la caída de velocidad a cero se
	# leía como impacto y se perdían capó y puertas al reaparecer.
	if vehicle._extras != null and vehicle._extras.has_method("reset_impact"):
		vehicle._extras.reset_impact()


## ¿El punto cae en el anillo de reciclado y fuera del cono frontal cuando el
## jugador avanza rápido? El cono usa el producto punto normalizado con su
## vector de velocidad/mirada y solo se aplica por encima de PLAYER_FAST_SPEED.
static func recycle_spawn_allowed(candidate: Vector3, player_pos: Vector3,
		forward: Vector3, fast: bool) -> bool:
	var offset := Vector3(candidate.x - player_pos.x, 0.0, candidate.z - player_pos.z)
	var dist := offset.length()
	if dist < RECYCLE_MIN_DISTANCE or dist > RECYCLE_MAX_DISTANCE:
		return false
	if not fast or forward.length_squared() < 0.0001:
		return true
	return offset.dot(forward.normalized()) / dist <= FRONT_CONE_DOT


## Busca un punto de carril libre en el anillo del jugador. Ordena primero las
## calles laterales o traseras (menor producto punto con su marcha) y devuelve
## Vector4(x, y, z, yaw) con el yaw alineado a la calle, o Vector4.ZERO si no
## encuentra ningún candidato con suelo libre.
static func _find_recycle_spawn(space_state: PhysicsDirectSpaceState3D,
		waypoint: Vector3, player_pos: Vector3, forward: Vector3,
		fast: bool) -> Vector4:
	var candidates := _recycle_candidates(player_pos, forward, fast, waypoint)
	for candidate in candidates:
		var point := Vector3(candidate.x, candidate.y, candidate.z)
		var ground := _ground_spawn(space_state, point)
		if ground != Vector3.ZERO:
			return Vector4(ground.x, ground.y, ground.z, candidate.w)
	return Vector4.ZERO


## Candidatos de todos los tramos de calle dentro del anillo, ordenados por
## prioridad (laterales/traseras primero si el jugador corre).
static func _recycle_candidates(player_pos: Vector3, forward: Vector3,
		fast: bool, waypoint: Vector3) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var flat_forward := Vector3(forward.x, 0.0, forward.z).normalized() if fast else Vector3.ZERO
	for crossing in RoadGraph.crossings():
		var dist := Vector2(crossing.x - player_pos.x, crossing.z - player_pos.z).length()
		if dist < RECYCLE_MIN_DISTANCE - CROSSING_MARGIN \
				or dist > RECYCLE_MAX_DISTANCE + CROSSING_MARGIN:
			continue
		_append_lane_candidates(out, crossing, player_pos, flat_forward, fast)
	out.sort_custom(func(a: Vector4, b: Vector4) -> bool:
		return _recycle_priority(a, player_pos, flat_forward, fast, waypoint) < _recycle_priority(b, player_pos, flat_forward, fast, waypoint))
	return out


## Cuatro carriles por cruce, uno por cada sentido de los dos tramos que salen
## al este y al sur (cada segmento queda cubierto una sola vez).
static func _append_lane_candidates(out: Array[Vector4], crossing: Vector3,
		player_pos: Vector3, forward: Vector3, fast: bool) -> void:
	var y := CityConfig.ROAD_Y
	var cx := crossing.x
	var cz := crossing.z
	var half := RECYCLE_SEGMENT_HALF
	var lane := RECYCLE_LANE_OFFSET
	_offer_lane(out, Vector4(cx + half, y, cz + lane, -PI * 0.5), player_pos, forward, fast)
	_offer_lane(out, Vector4(cx + half, y, cz - lane, PI * 0.5), player_pos, forward, fast)
	_offer_lane(out, Vector4(cx - lane, y, cz + half, PI), player_pos, forward, fast)
	_offer_lane(out, Vector4(cx + lane, y, cz + half, 0.0), player_pos, forward, fast)


static func _offer_lane(out: Array[Vector4], item: Vector4, player_pos: Vector3,
		forward: Vector3, fast: bool) -> void:
	var pos := Vector3(item.x, item.y, item.z)
	if not recycle_spawn_allowed(pos, player_pos, forward, fast):
		return
	if over_harbor_water(pos):
		return
	out.append(item)


## Prioridad: menor producto punto con la marcha (traseras y laterales) y, si
## el jugador no corre, cercanía al waypoint pedido.
static func _recycle_priority(candidate: Vector4, player_pos: Vector3,
		forward: Vector3, fast: bool, waypoint: Vector3) -> float:
	var pos := Vector3(candidate.x, candidate.y, candidate.z)
	if fast and forward.length_squared() > 0.0001:
		var offset := Vector3(candidate.x - player_pos.x, 0.0, candidate.z - player_pos.z)
		if offset.length_squared() > 0.0001:
			return offset.normalized().dot(forward)
	return pos.distance_to(waypoint)


## Rayo al suelo en el punto candidato para no colocar el coche en el aire ni
## sobre el agua; devuelve el punto a 1 m del suelo o Vector3.ZERO si falla.
static func _ground_spawn(space_state: PhysicsDirectSpaceState3D, point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3(0.0, 5.0, 0.0), point + Vector3(0.0, -10.0, 0.0))
	query.collision_mask = 1
	var result = space_state.intersect_ray(query)
	if result and result.position.y > -1.0 and result.position.y < 2.0:
		return result.position + Vector3(0.0, 1.0, 0.0)
	return Vector3.ZERO


## ¿El punto cae sobre la lámina sin colisión (x 330..470, |z| <= 110)?
static func over_harbor_water(position3: Vector3) -> bool:
	return CityConfig.over_water(position3, HARBOR_MARGIN)
