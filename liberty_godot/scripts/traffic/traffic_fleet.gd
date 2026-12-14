class_name TrafficFleet
extends Node

## Gestor de flota de tráfico: indexa los vehículos del grupo traffic por
## carril una vez por tick y resuelve el líder de cada uno con
## LaneLeaderIndex en O(N log N), sin el doble bucle O(N por N).
## Es un índice consultivo: no modifica la conducción ni los sensores.

const CityConfig := preload("res://scripts/world/city_config.gd")

## Índice de líderes creado una sola vez al instanciar el gestor.
var _lane_index: LaneLeaderIndex = LaneLeaderIndex.new()
var _vehicles: Array = []
var _slot_by_id: Dictionary = {}


func _physics_process(_delta: float) -> void:
	tick()


## Reconstruye el índice con la foto actual del grupo traffic.
func tick() -> void:
	if not is_inside_tree():
		return
	_vehicles = AiScheduler.nodes(&"traffic")
	_lane_index.begin_frame(_vehicles.size())
	_slot_by_id.clear()
	for i in _vehicles.size():
		var vehicle = _vehicles[i]
		if not (vehicle is Node3D) or not is_instance_valid(vehicle):
			continue
		var node := vehicle as Node3D
		_slot_by_id[node.get_instance_id()] = i
		var frame := _lane_frame(node)
		_lane_index.set_entry(i, int(frame[0]), float(frame[1]))
	_lane_index.build()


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


## Carril y avance longitudinal de un vehículo sobre la cuadrícula.
## El eje dominante del rumbo parte la ciudad en calles verticales u
## horizontales. El carril fija la calle más cercana y el sentido, y el
## avance crece en el sentido de marcha para ordenar la fila.
func _lane_frame(node: Node3D) -> Array:
	var heading := _heading_of(node)
	var pos := node.global_position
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
	return [lane_id, along]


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
