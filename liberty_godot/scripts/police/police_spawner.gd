extends Node3D
## Patrullas por nivel de búsqueda: una por estrella (máximo cuatro). La reserva
## se crea al arrancar con cuatro mexicanas y cuatro texanas, y sale a la calle
## la de la jurisdicción donde está el jugador. Vuelven a la reserva sin testigos.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const PATROL_SCENE := preload("res://scenes/police/police_patrol.tscn")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")
const OfficerDeployer := preload("res://scripts/police/officer_deployer.gd")
const PoliceReserve := preload("res://scripts/police/police_reserve.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
const VehicleSwapEvasion := preload("res://scripts/police/vehicle_swap_evasion.gd")

const MAX_PATROLS := 4
const COUNTRIES: Array[StringName] = [&"mx", &"tx"]
## Una patrulla sale entre estos metros del jugador.
const SEND_NEAR := 60.0
const SEND_FAR := 170.0
const SEND_EVERY := 3.0
const TRIES := 12
const WreckRecovery := preload("res://scripts/traffic/wreck_recovery.gd")
## Ya no pinta nada: más lejos que esto, o sin búsqueda y fuera de la vista.
const RETIRE_FAR := 280.0
const RETIRE_IDLE := 60.0
const OFFICER_FAR := 130.0
const RIDE := 0.9
const BELOW := Vector3(0.0, -60.0, 0.0)

var patrols: Array[VehicleBody3D] = []
var _player: Node3D = null
var _send_timer := 0.0
var _route := LaneRoute.new()


func _ready() -> void:
	add_child(VehicleSwapEvasion.new())
	for country in COUNTRIES:
		for _i in MAX_PATROLS:
			var patrol := PATROL_SCENE.instantiate() as VehicleBody3D
			# El uniforme se elige al entrar al árbol (scene_skin.gd).
			patrol.set_meta(&"variant", "tx" if country == &"tx" else "")
			patrol.set_meta(&"country", country)
			patrol.position = BELOW
			add_child(patrol)
			_rest(patrol)
			patrols.append(patrol)
	OfficerDeployer.stock(self, MAX_PATROLS * OfficerDeployer.SIDE_OFFSETS.size())
	GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	var sweep := Timer.new()
	sweep.wait_time = 0.5
	sweep.autostart = true
	sweep.timeout.connect(LightFrame.run.bind(_sweep))
	add_child(sweep)


func _on_vehicle_destroyed(patrol) -> void:
	if patrol in patrols:
		WreckRecovery.remember(patrol)


func _physics_process(delta: float) -> void:
	_send_timer = maxf(_send_timer - delta, 0.0)
	if WantedManager.stars <= 0 or _send_timer > 0.0 \
			or active_count() >= mini(WantedManager.stars, MAX_PATROLS):
		return
	_send_timer = SEND_EVERY if _send_patrol() else 0.5


func active_count() -> int:
	var total := 0
	for patrol in patrols:
		total += int(patrol.visible and not patrol.is_in_group(&"wrecks"))
	return total


func _send_patrol() -> bool:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return false
	var here := WantedManager.search_center()
	for patrol in patrols:
		if not patrol.visible and patrol.get_meta(&"country") == OfficerDeployer.country_at(here.z):
			return _place(patrol, here)
	return false


## Sobre un carril, rodando hacia la zona de búsqueda y fuera de la vista.
func _place(patrol: VehicleBody3D, here: Vector3) -> bool:
	var spots := RoadGraphIndex.ring_crossings(RoadGraph.graph(), here, SEND_NEAR, SEND_FAR)
	var camera := get_viewport().get_camera_3d()
	for _i in mini(TRIES, spots.size()):
		var spot: Vector3 = spots.pick_random()
		if OfficerDeployer.country_at(spot.z) != patrol.get_meta(&"country") or CorridorMap.water_at(spot.x, spot.z, 2.0) >= 0:
			continue
		if camera != null and camera.is_position_in_frustum(spot):
			continue
		_route.attach(spot, here - spot)
		if _route.lane_point().distance_to(here) > SEND_NEAR * 0.7:
			_wake(patrol, _route.lane_point(), _route.heading)
			return true
	return false


func _wake(patrol: VehicleBody3D, spot: Vector3, heading: Vector3) -> void:
	patrol.process_mode = Node.PROCESS_MODE_INHERIT
	patrol.visible = true
	patrol.global_transform = Transform3D(Basis.looking_at(heading), Vector3(spot.x, RIDE, spot.z))
	patrol.linear_velocity = heading * 10.0
	patrol.angular_velocity = Vector3.ZERO
	patrol.reset_physics_interpolation()
	patrol.start_shift()
	WreckRecovery.restore(patrol)
	patrol.add_to_group(&"police")
	patrol.add_to_group(&"vehicles")


func _rest(patrol: VehicleBody3D) -> void:
	patrol.visible = false
	patrol.process_mode = Node.PROCESS_MODE_DISABLED
	patrol.global_position = BELOW
	patrol.remove_from_group(&"police")
	patrol.remove_from_group(&"vehicles")


## Dos veces por segundo: patrullas y oficiales que ya nadie necesita.
func _sweep() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return
	var here := _player.global_position
	for patrol in patrols:
		if patrol.visible and not patrol.controlled and _is_done(patrol, here):
			_rest(patrol)
	for officer in get_tree().get_nodes_in_group(&"police_officers"):
		if officer.get_parent() == self and officer.global_position.distance_to(here) > OFFICER_FAR:
			PoliceReserve.leave(officer)


func _is_done(patrol: VehicleBody3D, here: Vector3) -> bool:
	var distance := patrol.global_position.distance_to(here)
	if patrol.is_in_group(&"wrecks"):
		return WreckRecovery.is_cold(patrol, distance)
	if distance > RETIRE_FAR \
			and patrol.global_position.distance_to(WantedManager.search_center()) > RETIRE_FAR:
		return true
	if WantedManager.stars > 0 and patrol.get_meta(&"country") == OfficerDeployer.country_at(here.z):
		return false
	var camera := get_viewport().get_camera_3d()
	return distance > RETIRE_IDLE and (camera == null
		or not camera.is_position_in_frustum(patrol.global_position))
