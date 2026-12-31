class_name TrafficFleet
extends Node

## Gestor de flota: ordena por carril los coches con ruta y le dice a cada uno
## qué hueco tiene hasta el de delante (LaneRoute.gap), para que hagan fila sin
## rayos ni comparaciones de todos con todos. También alimenta el registro de
## aproximaciones a cruces y la preempción por vehículos de emergencia.
## shortcut: el líder solo se busca en la misma recta, si hacen falta filas que
## doblen la esquina hay que sumar el tramo siguiente de cada ruta.

const RoadGraph := preload("res://scripts/world/road_graph.gd")
const LightFrame := preload("res://scripts/core/light_frame.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
## Radio alrededor de la referencia donde se vigilan emergencias para preempción.
const EMERGENCY_NEAR_SQ := 120.0 * 120.0
const CROSSING_REACH := 18.0
## La flota se reordena a 20 Hz: cada tercio en un cuadro sin física.
const EVERY := 3

var _lane_index: LaneLeaderIndex = LaneLeaderIndex.new()
var _approach_registry: IntersectionApproachRegistry = IntersectionApproachRegistry.new()
var _preempt_coord: EmergencyPreemptionCoordinator = EmergencyPreemptionCoordinator.new()
var _turn := 0
var _elapsed := 0.0
var _vehicles: Array = []
var _emergency_positions: Array[Vector3] = []
var _emergency_forwards: Array[Vector3] = []


func _process(delta: float) -> void:
	_elapsed += delta
	if not LightFrame.now():
		return
	_turn = (_turn + 1) % EVERY
	match _turn:
		0: _index_fleet()
		1: _feed_gaps()
		2:
			_update_preemption(AiScheduler.focus_pos(), _elapsed)
			_elapsed = 0.0


## Las tres partes seguidas, para quien necesite el índice al momento.
func tick(delta: float = 0.0) -> void:
	if not is_inside_tree():
		return
	_index_fleet()
	_feed_gaps()
	_update_preemption(AiScheduler.focus_pos(), delta)


## Reconstruye el índice con la foto actual del grupo traffic.
func _index_fleet() -> void:
	_vehicles = AiScheduler.nodes(&"traffic")
	_lane_index.begin_frame(_vehicles.size())
	_approach_registry.begin_tick()
	for i in _vehicles.size():
		_index_vehicle(i)
	_lane_index.build()


func _feed_gaps() -> void:
	for i in _vehicles.size():
		_feed_gap(i)


## Fuera de la fila van el coche del jugador, los guardados y los que aún no
## tienen ruta: reciben un carril propio que nadie comparte.
func _is_queued(vehicle) -> bool:
	return is_instance_valid(vehicle) and vehicle.visible and not vehicle.controlled \
		and vehicle.route.ready()


## El carril se identifica por su distancia al origen y por el sentido de marcha.
func _index_vehicle(slot: int) -> void:
	var vehicle = _vehicles[slot]
	if not _is_queued(vehicle):
		_lane_index.set_entry(slot, -1 - slot, 0.0)
		return
	var way: Vector3 = vehicle.route.heading
	var along_x := absf(way.x) > absf(way.z)
	var lateral: float = vehicle.route.lane_point().dot(LaneRoute.right(way).abs())
	var lane_id := (roundi(lateral) + 8192) * 4 + (2 if along_x else 0) + (1 if way.x + way.z > 0.0 else 0)
	_lane_index.set_entry(slot, lane_id, vehicle.global_position.dot(way))
	# La preempción solo se evalúa cerca del jugador: más lejos nadie lee el registro.
	if vehicle.global_position.distance_squared_to(AiScheduler.focus_pos()) < EMERGENCY_NEAR_SQ \
			and RoadGraph.near_crossing(vehicle.global_position, CROSSING_REACH):
		_approach_registry.register_approach(vehicle.get_instance_id(),
			IntersectionApproachRegistry.Axis.EAST_WEST if along_x
			else IntersectionApproachRegistry.Axis.NORTH_SOUTH)


func _feed_gap(slot: int) -> void:
	var vehicle = _vehicles[slot]
	if not _is_queued(vehicle):
		return
	vehicle.route.gap = _lane_index.get_leader_gap(slot)
	var leader := _lane_index.get_leader_slot(slot)
	if leader >= 0 and is_instance_valid(_vehicles[leader]):
		vehicle.route.gap_half = _vehicles[leader].route.half_length


## Registro de aproximaciones compartido con los semáforos, para que lean
## su fase cuando hay preempción de emergencia activa.
func approach_registry() -> IntersectionApproachRegistry:
	return _approach_registry


## Fase actual del registro de aproximaciones a cruces.
func approach_phase() -> int:
	return _approach_registry.get_phase()


## Vehículos registrados en el último tick sobre el eje pedido.
func approach_count(axis: int) -> int:
	return _approach_registry.approach_count(axis)


## Con emergencias cerca de la referencia, el coordinador evalúa el cruce más
## cercano a la primera. Sin ellas, el registro avanza su fase con normalidad.
func _update_preemption(reference: Vector3, delta: float) -> void:
	_emergency_positions.clear()
	_emergency_forwards.clear()
	var nearest_pos := Vector3.ZERO
	var nearest_sq := INF
	for node in AiScheduler.nodes(&"police"):
		if not is_instance_valid(node) or not (node is Node3D) or not node.visible:
			continue
		var body := node as Node3D
		var pos: Vector3 = body.global_position
		var dist_sq: float = pos.distance_squared_to(reference)
		if dist_sq > EMERGENCY_NEAR_SQ:
			continue
		_emergency_positions.append(pos)
		_emergency_forwards.append(_heading_of(body))
		if dist_sq < nearest_sq:
			nearest_sq = dist_sq
			nearest_pos = pos
	if _emergency_positions.is_empty():
		_approach_registry.clear_preemption()
		_approach_registry.step(delta)
		return
	_preempt_coord.update_intersection(_approach_registry, RoadGraph.nearest_crossing(nearest_pos),
		_emergency_positions, _emergency_forwards, delta)


## Rumbo plano del vehículo: su velocidad si se mueve, su frente si no.
func _heading_of(node: Node3D) -> Vector3:
	if node is VehicleBody3D:
		var vel: Vector3 = (node as VehicleBody3D).linear_velocity
		vel.y = 0.0
		if vel.length() > 0.5:
			return vel.normalized()
	var forward := -node.global_transform.basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
