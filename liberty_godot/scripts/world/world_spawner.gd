extends Node3D
## Reserva fija de tráfico y peatones: se construye entera al arrancar y
## sim_director.gd la recoloca durante la partida. Aquí nadie elige sitio: todo
## nace dormido bajo el suelo. Las ocho patrullas que completan los 36 vehículos
## son de police_spawner.gd.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const PEDESTRIAN_SCENE := preload("res://scenes/pedestrian/pedestrian.tscn")
const PedestrianRoles := preload("res://scripts/pedestrian/pedestrian_roles.gd")
const PedestrianTraits := preload("res://scripts/pedestrian/pedestrian_traits.gd")
const VehicleCli := preload("res://scripts/vehicle/vehicle_cli.gd")
const TrafficFleet := preload("res://scripts/traffic/traffic_fleet.gd")
const TrafficRespawn := preload("res://scripts/traffic/traffic_respawn.gd")
const OuterTrafficLights := preload("res://scripts/world/outer_traffic_light_grid.gd")
const SimDirector := preload("res://scripts/world/sim_director.gd")

## Coches de la reserva por clase: 28. suv_family es la pickup doble cabina.
const CARS := {
	"corolla": 5, "hatch_econ": 4, "sedan": 3, "suv_family": 6, "truck": 2,
	"van_cargo": 2, "ls400": 2, "aston_gt": 1, "tow": 1, "trailer": 2}
const PEDESTRIANS := 48
## Altura del chasis en reposo por clase, medida con la suspensión ya asentada.
const RIDE := {
	"corolla": 0.75, "hatch_econ": 0.71, "sedan": 0.79, "suv_family": 0.92, "truck": 1.26,
	"van_cargo": 0.88, "ls400": 0.81, "aston_gt": 0.89, "tow": 1.26, "trailer": 1.29}
const LENGTHS := {"trailer": 13.6, "truck": 6.0, "tow": 6.0, "van_cargo": 5.6}
const FINISHES: Array[float] = [1.0, 0.9, 0.75, 0.62]
const BELOW := Vector3(0.0, -60.0, 0.0)


func _ready() -> void:
	AiScheduler.install(get_tree())
	var cars := _build_cars()
	var peds := _build_pedestrians()
	var cli := VehicleCli.new()
	cli.name = "VehicleCli"
	add_child(cli)
	cli.apply_deferred_startup()
	var fleet := TrafficFleet.new()
	fleet.name = "TrafficFleet"
	fleet.add_to_group("traffic_fleet")
	add_child(fleet)
	# Tras la flota: así enlazan el registro de prioridad de emergencias.
	add_child(OuterTrafficLights.new())
	var director := get_node_or_null(^"../SimDirector") as SimDirector
	if director != null:
		director.adopt(cars, peds)
	GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)


func _on_vehicle_destroyed(car) -> void:
	if car.get_parent() == self:
		TrafficRespawn.WreckRecovery.remember(car)


func _build_cars() -> Array:
	var cars := []
	for kind: String in CARS:
		for _i in CARS[kind]:
			var index := cars.size()
			var car := TrafficFactory.create(kind, FINISHES[index % FINISHES.size()])
			car.position = BELOW
			car.set_meta(TrafficRespawn.META_RIDE, RIDE[kind])
			car.route.setup(LENGTHS.get(kind, 4.6), index)
			add_child(car)
			cars.append(car)
	return cars


## Cada peatón lleva arquetipo (civil, curioso o pandillero) y rasgos propios.
func _build_pedestrians() -> Array:
	var peds := []
	for _i in PEDESTRIANS:
		var ped := PEDESTRIAN_SCENE.instantiate()
		ped.position = BELOW
		add_child(ped)
		_attach(ped, "Roles", PedestrianRoles)
		_attach(ped, "Traits", PedestrianTraits)
		peds.append(ped)
	return peds


func _attach(ped: Node, title: String, script: Script) -> void:
	var node := Node.new()
	node.name = title
	node.set_script(script)
	ped.add_child(node)
