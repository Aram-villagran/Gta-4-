extends Node3D
## Vehículos que prestan los contactos, uno por uso: el del encargo en curso y el
## camión de trabajo del muelle. Salen del grupo "traffic" para que tomarlos no
## sea robo ni los recicle el tráfico, y se quedan aparcados al bajarse el jugador.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")

## Distancia a la que un vehículo prestado y sin conductor se retira.
const LEAVE_DISTANCE := 150.0
## Hueco que debe estar libre de otros vehículos para sacar uno.
const BAY_RADIUS := 6.0
const RIDE_HEIGHT := 1.0

var _cars := {}


## ¿No hay ningún vehículo estorbando en la salida?
func is_clear(at: Vector3) -> bool:
	for other in get_tree().get_nodes_in_group(&"vehicles"):
		if not other.is_queued_for_deletion() and other.global_position.distance_to(at) < BAY_RADIUS:
			return false
	return true


## Saca un vehículo mirando a la calle oeste. Sustituye al anterior de ese uso.
func lend(use: StringName, kind: String, at: Vector3) -> VehicleBody3D:
	retire(use)
	var vehicle := TrafficFactory.create(kind)
	vehicle.position = at + Vector3.UP * RIDE_HEIGHT
	vehicle.rotation.y = PI * 0.5
	add_child(vehicle)
	vehicle.remove_from_group(&"traffic")
	vehicle.set_meta(VehicleAccess.PARKED, vehicle.global_position)
	_cars[use] = vehicle
	return vehicle


## Vehículo prestado para ese uso, o null si ya no existe o es chatarra.
func lent(use: StringName) -> VehicleBody3D:
	var vehicle = _cars.get(use)
	if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion() \
			or vehicle.is_in_group(&"wrecks"):
		return null
	return vehicle


## Entregado: se queda donde está, pero ya no se puede volver a subir.
func hand_over(use: StringName) -> void:
	var vehicle := lent(use)
	if vehicle != null:
		vehicle.remove_from_group(&"vehicles")


func retire(use: StringName) -> void:
	var vehicle := lent(use)
	if vehicle != null and not vehicle.is_in_group(&"player_vehicle"):
		vehicle.queue_free()
	_cars.erase(use)


## Sin conductor siguen aparcados (si no, los movería la IA de tráfico) y, con el
## jugador lejos, se retiran. La chatarra la recoge VehicleHealth. La distancia es
## en planta: los interiores de los locales están 200 m bajo la calle.
func tick(focus: Vector3) -> void:
	for use: StringName in _cars:
		var vehicle := lent(use)
		if vehicle == null or vehicle.is_in_group(&"player_vehicle"):
			continue
		var gap := vehicle.global_position - focus
		if Vector2(gap.x, gap.z).length() > LEAVE_DISTANCE:
			vehicle.queue_free()
		elif not vehicle.has_meta(VehicleAccess.PARKED):
			vehicle.set_meta(VehicleAccess.PARKED, vehicle.global_position)
