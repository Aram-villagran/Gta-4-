extends Node3D
## Pobla el distrito con tráfico civil y peatones al arrancar.
## Mantiene un número fijo de cada entidad y las recicla cuando salen de rango.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const StreetDestruction := preload("res://scripts/world/street_destruction.gd")
const PEDESTRIAN_SCENE := preload("res://scenes/pedestrian/pedestrian.tscn")

## Mezcla de clases: mayoría de sedanes, con SUV, deportivos y camiones.
const TRAFFIC_MIX: Array[String] = [
	"sedan", "sedan", "suv", "sports", "truck",
	"sedan", "suv", "sports", "truck", "sedan"]

const TRAFFIC_COUNT := 10
const PEDESTRIAN_COUNT := 24

const STREET_X: Array[float] = [-100.0, -50.0, 0.0, 50.0, 100.0]
const STREET_Z: Array[float] = [-75.0, -25.0, 25.0, 75.0]
const SIDEWALK_Y := 0.18

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 987654321
	_spawn_traffic()
	_spawn_pedestrians()
	StreetDestruction.populate(self)


func _spawn_traffic() -> void:
	for i in TRAFFIC_COUNT:
		var vehicle := TrafficFactory.create(TRAFFIC_MIX[i % TRAFFIC_MIX.size()])
		var pos := _random_street_position()
		vehicle.position = pos + Vector3(0.0, 1.0, 0.0)
		vehicle.rotation = Vector3(0.0, _random_cardinal_yaw(), 0.0)
		add_child(vehicle)


func _spawn_pedestrians() -> void:
	for i in PEDESTRIAN_COUNT:
		var ped := PEDESTRIAN_SCENE.instantiate()
		var pos := _random_sidewalk_position()
		ped.position = pos + Vector3(0.0, 1.0, 0.0)
		add_child(ped)
		_attach_roles(ped)


## Cada peatón civil recibe un arquetipo: civil, curioso con teléfono o pandillero.
func _attach_roles(ped: Node) -> void:
	var roles := Node.new()
	roles.name = "Roles"
	roles.set_script(load("res://scripts/pedestrian/pedestrian_roles.gd"))
	ped.add_child(roles)


func _random_street_position() -> Vector3:
	# Elegir una calle (x fijo, z variable) o (z fijo, x variable)
	if _rng.randf() < 0.5:
		var sx: float = STREET_X[_rng.randi_range(0, STREET_X.size() - 1)]
		var z := _rng.randf_range(-120.0, 120.0)
		return Vector3(sx + _rng.randf_range(-2.0, 2.0), 0.0, z)
	else:
		var sz: float = STREET_Z[_rng.randi_range(0, STREET_Z.size() - 1)]
		var x := _rng.randf_range(-120.0, 120.0)
		return Vector3(x, 0.0, sz + _rng.randf_range(-2.0, 2.0))


func _random_sidewalk_position() -> Vector3:
	# Elegir una manzana y una posición en el perímetro de la acera
	var col := _rng.randi_range(0, 3)
	var row := _rng.randi_range(0, 2)
	var center := Vector3(-75.0 + col * 50.0, SIDEWALK_Y, -50.0 + row * 50.0)
	var side := _rng.randi_range(0, 3)
	var half := 16.5
	match side:
		0:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, -half)
		1:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, half)
		2:
			return center + Vector3(-half, 0.0, _rng.randf_range(-half, half))
		_:
			return center + Vector3(half, 0.0, _rng.randf_range(-half, half))


func _random_cardinal_yaw() -> float:
	var yaws: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	return yaws[_rng.randi_range(0, 3)]