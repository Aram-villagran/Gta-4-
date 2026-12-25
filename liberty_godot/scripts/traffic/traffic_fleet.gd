class_name TrafficFleet
extends Node

## Gestor de flota de tráfico: indexa los vehículos del grupo traffic por
## carril una vez por tick y resuelve el líder de cada uno con
## LaneLeaderIndex en O(N log N), sin el doble bucle O(N por N).
## En el mismo tick asigna el nivel LOD de cada vehículo con
## TrafficLodTierSolver, registra las aproximaciones a cruces con
## IntersectionApproachRegistry y contabiliza la cadencia (1/4, 1/12) de los
## vehículos no controlados con TrafficLodActuator. El dueño único de
## `set_physics_process` y `visible` es sim_director.gd, no este gestor.
## EmergencyPreemptionCoordinator actualiza la fase del registro cuando
## hay vehículos de emergencia activos cerca de un cruce.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
## Radio alrededor de la referencia donde se vigilan emergencias para preempción.
const EMERGENCY_NEAR_SQ := 120.0 * 120.0

## Índice de líderes creado una sola vez al instanciar el gestor.
var _lane_index: LaneLeaderIndex = LaneLeaderIndex.new()
var _lod_solver: TrafficLodTierSolver = TrafficLodTierSolver.new()
var _approach_registry: IntersectionApproachRegistry = IntersectionApproachRegistry.new()
var _lod_actuator: TrafficLodActuator = TrafficLodActuator.new()
var _preempt_coord: EmergencyPreemptionCoordinator = EmergencyPreemptionCoordinator.new()
var _vehicles: Array = []
var _slot_by_id: Dictionary = {}
var _tier_by_id: Dictionary = {}
## Niveles del tick anterior: se intercambia con _tier_by_id para no reservar otro.
var _prev_tiers: Dictionary = {}
var _emergency_positions: Array[Vector3] = []
var _emergency_forwards: Array[Vector3] = []
var _tick_counter: int = 0


func _physics_process(delta: float) -> void:
	tick(delta)


## Reconstruye el índice con la foto actual del grupo traffic y actualiza
## los presupuestos LOD y el registro de aproximaciones del mismo tick.
func tick(delta: float = 0.0) -> void:
	if not is_inside_tree():
		return
	_vehicles = AiScheduler.nodes(&"traffic")
	_lane_index.begin_frame(_vehicles.size())
	_lod_solver.begin_frame()
	_lod_actuator.begin_tick()
	_approach_registry.begin_tick()
	_tick_counter += 1
	var recycled: Dictionary = _prev_tiers
	_prev_tiers = _tier_by_id
	_tier_by_id = recycled
	_tier_by_id.clear()
	_slot_by_id.clear()
	var reference := _reference_position()
	for i in _vehicles.size():
		var vehicle = _vehicles[i]
		# Primero la validez: `is` sobre un nodo liberado ya es un error.
		if not is_instance_valid(vehicle) or not (vehicle is Node3D):
			continue
		_tick_vehicle(i, vehicle as Node3D, reference)
	_lane_index.build()
	_update_preemption(reference, delta)


## Registra un vehículo en el índice de líderes, su nivel LOD según la
## distancia a la referencia y su aproximación si está junto a un cruce.
func _tick_vehicle(slot: int, node: Node3D, reference: Vector3) -> void:
	var id: int = node.get_instance_id()
	var pos: Vector3 = node.global_position
	_slot_by_id[id] = slot
	var axis: int = _index_lane(slot, node, pos)
	var prev_tier: int = int(_prev_tiers.get(id, TrafficLodTierSolver.Tier.DATA))
	var dist: float = pos.distance_to(reference)
	var tier: int = _lod_solver.evaluate_tier(dist, prev_tier)
	_tier_by_id[id] = tier
	if not bool(node.get("controlled")):
		_lod_actuator.apply_to_vehicle(node, tier, _tick_counter, slot)
	if TrafficAI.near_intersection(pos):
		_approach_registry.register_approach(id, axis)


## Slot del líder del vehículo en la última foto, o -1 si no hay líder.
func leader_slot_for(vehicle) -> int:
	if vehicle == null or not is_instance_valid(vehicle):
		return -1
	var slot: int = int(_slot_by_id.get(vehicle.get_instance_id(), -1))
	if slot < 0:
		return -1
	return _lane_index.get_leader_slot(slot)


## Vehículo líder del vehículo dado, o null si circula en cabeza de carril.
func leader_vehicle_for(vehicle) -> Node:
	var leader_slot: int = leader_slot_for(vehicle)
	if leader_slot < 0 or leader_slot >= _vehicles.size():
		return null
	var leader = _vehicles[leader_slot]
	return leader if is_instance_valid(leader) else null


## Distancia al líder en metros, o INF si no hay líder.
func leader_gap_for(vehicle) -> float:
	if vehicle == null or not is_instance_valid(vehicle):
		return INF
	var slot: int = int(_slot_by_id.get(vehicle.get_instance_id(), -1))
	if slot < 0:
		return INF
	return _lane_index.get_leader_gap(slot)


## Nivel LOD asignado al vehículo en el último tick, o DATA si no se siguió.
func lod_tier_for(vehicle) -> int:
	if vehicle == null or not is_instance_valid(vehicle):
		return TrafficLodTierSolver.Tier.DATA
	return int(_tier_by_id.get(vehicle.get_instance_id(), TrafficLodTierSolver.Tier.DATA))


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


## Actualiza la fase del registro: con emergencias cerca de la referencia,
## el coordinador evalúa el cruce más cercano a la emergencia más próxima.
## Sin emergencias, el registro avanza su fase con normalidad.
func _update_preemption(reference: Vector3, delta: float) -> void:
	_emergency_positions.clear()
	_emergency_forwards.clear()
	var nearest_pos := Vector3.ZERO
	var nearest_sq := INF
	for node in AiScheduler.nodes(&"police"):
		if not is_instance_valid(node) or not (node is Node3D):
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
	var crossing := RoadGraph.nearest_crossing(nearest_pos)
	_preempt_coord.update_intersection(_approach_registry, crossing,
		_emergency_positions, _emergency_forwards, delta)


## Indexa el carril y el avance longitudinal de un vehículo sobre la cuadrícula
## y devuelve su eje de aproximación.
## El eje dominante del rumbo parte la ciudad en calles verticales u
## horizontales. El carril fija la calle más cercana y el sentido, y el
## avance crece en el sentido de marcha para ordenar la fila.
func _index_lane(slot: int, node: Node3D, pos: Vector3) -> int:
	var heading := _heading_of(node)
	var along_x: bool = absf(heading.x) >= absf(heading.z)
	var sign: float = 1.0
	var along: float = 0.0
	var lateral: float = 0.0
	var street: int = 0
	if along_x:
		sign = 1.0 if heading.x >= 0.0 else -1.0
		along = pos.x * sign
		lateral = pos.z
		street = roundi((lateral - CityConfig.STREET_Z0) / CityConfig.PITCH)
	else:
		sign = 1.0 if heading.z >= 0.0 else -1.0
		along = pos.z * sign
		lateral = pos.x
		street = roundi((lateral - CityConfig.STREET_X0) / CityConfig.PITCH)
	var lane_id: int = (street + 64) * 4 + (2 if along_x else 0) + (1 if sign > 0.0 else 0)
	_lane_index.set_entry(slot, lane_id, along)
	return IntersectionApproachRegistry.Axis.EAST_WEST if along_x \
		else IntersectionApproachRegistry.Axis.NORTH_SOUTH


## Posición de referencia para los niveles LOD: el jugador si existe.
func _reference_position() -> Vector3:
	var player = get_tree().get_first_node_in_group("player")
	if player is Node3D:
		return (player as Node3D).global_position
	return Vector3.ZERO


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
