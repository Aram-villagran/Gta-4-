extends Node3D
## Central de emergencias: escucha las señales globales y despacha ambulancias y
## camiones de bomberos cerca del incidente. Mantiene enfriamientos por servicio
## para no saturar la calle y limpia las unidades que ya han terminado.

const AmbulanceScript := preload("res://scripts/emergency/ambulance.gd")
const FireTruckScript := preload("res://scripts/emergency/fire_truck.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")

const AMBULANCE_COOLDOWN := 8.0
const FIRE_COOLDOWN := 10.0
const MAX_AMBULANCES := 2
const MAX_FIRE_TRUCKS := 2
const SPAWN_MIN_DIST := 30.0
const SPAWN_MAX_DIST := 45.0
## Margen de seguridad alrededor de la lámina del puerto y sondas de respaldo.
const HARBOR_MARGIN := 4.0
const FALLBACK_PROBES := 12

var _ambulances: Array = []
var _fire_trucks: Array = []
## Peatones caídos en espera de ambulancia (en cooldown o flota llena).
var _pending_ambulance_peds: Array = []
var _ambulance_timer := 0.0
var _fire_timer := 0.0


func _ready() -> void:
	GlobalSignals.pedestrian_down.connect(_on_ped_down)
	GlobalSignals.vehicle_fire_started.connect(_on_vehicle_fire)
	GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)


func _process(delta: float) -> void:
	_ambulance_timer = maxf(_ambulance_timer - delta, 0.0)
	_fire_timer = maxf(_fire_timer - delta, 0.0)
	_cleanup()
	_flush_pending_ambulances()


## Crea una ambulancia rumbo al peatón si queda hueco en la flota.
func dispatch_ambulance(ped) -> Node:
	_cleanup()
	if _ambulances.size() >= MAX_AMBULANCES:
		return null
	if ped == null or not is_instance_valid(ped) or not (ped is Node3D):
		return null
	# La bahía no tiene suelo: la ambulancia iría en recta sobre el agua.
	if CityConfig.over_water((ped as Node3D).global_position, HARBOR_MARGIN):
		return null
	var ambulance: Node = AmbulanceScript.new()
	ambulance.name = "Ambulance"
	ambulance.set_target(ped)
	add_child(ambulance)
	ambulance.global_position = _spawn_position_near(
		(ped as Node3D).global_position)
	_ambulances.append(ambulance)
	return ambulance


## Crea un camión de bomberos rumbo a un vehículo o a una posición en llamas.
func dispatch_fire_truck(target) -> Node:
	_cleanup()
	if _fire_trucks.size() >= MAX_FIRE_TRUCKS:
		return null
	var base := Vector3.ZERO
	if target is Vector3:
		base = target
	elif target != null and is_instance_valid(target) and target is Node3D:
		base = (target as Node3D).global_position
	else:
		return null
	# La bahía no tiene suelo: el camión iría en recta sobre el agua.
	if CityConfig.over_water(base, HARBOR_MARGIN):
		return null
	var truck: Node = FireTruckScript.new()
	truck.name = "FireTruck"
	truck.set_target(target)
	add_child(truck)
	truck.global_position = _spawn_position_near(base)
	_fire_trucks.append(truck)
	return truck


func ambulance_count() -> int:
	_cleanup()
	return _ambulances.size()


func fire_truck_count() -> int:
	_cleanup()
	return _fire_trucks.size()


## Peatones en espera de ambulancia (cooldown o flota completa).
func pending_ambulance_count() -> int:
	return _pending_ambulance_peds.size()


func is_ambulance_cooldown() -> bool:
	return _ambulance_timer > 0.0


func is_fire_cooldown() -> bool:
	return _fire_timer > 0.0


## Libera todas las unidades despachadas y vacía las listas (pruebas).
func clear_all() -> void:
	for unit in _ambulances:
		if is_instance_valid(unit):
			unit.queue_free()
	for unit in _fire_trucks:
		if is_instance_valid(unit):
			unit.queue_free()
	_ambulances.clear()
	_fire_trucks.clear()
	_pending_ambulance_peds.clear()


func _on_ped_down(ped, _position: Vector3) -> void:
	if ped == null or not is_instance_valid(ped):
		return
	if ped.has_method("get_state") and ped.get_state() == "dead":
		return
	_cleanup()
	if _ambulance_timer > 0.0 or _ambulances.size() >= MAX_AMBULANCES:
		_enqueue_ambulance(ped)
		return
	if dispatch_ambulance(ped) != null:
		_ambulance_timer = AMBULANCE_COOLDOWN


## Anota al peatón una sola vez: al liberarse hueco/cooldown se despacha.
func _enqueue_ambulance(ped) -> void:
	if not _pending_ambulance_peds.has(ped):
		_pending_ambulance_peds.append(ped)


## Despacha la cola mientras haya hueco y sin cooldown, descartando inválidos.
func _flush_pending_ambulances() -> void:
	while not _pending_ambulance_peds.is_empty() \
			and _ambulance_timer <= 0.0 \
			and _ambulances.size() < MAX_AMBULANCES:
		var ped = _pending_ambulance_peds[0]
		_pending_ambulance_peds.remove_at(0)
		if not _still_needs_ambulance(ped):
			continue
		if dispatch_ambulance(ped) != null:
			_ambulance_timer = AMBULANCE_COOLDOWN


## Sigue necesitando ambulancia: válido, caído y no muerto ni reanimado.
func _still_needs_ambulance(ped) -> bool:
	if ped == null or not is_instance_valid(ped) or not (ped is Node3D):
		return false
	if ped.has_method("get_state") and ped.get_state() == "dead":
		return false
	return not ped.has_method("is_downed") or bool(ped.is_downed())


func _on_vehicle_fire(vehicle) -> void:
	if _fire_timer > 0.0:
		return
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if dispatch_fire_truck(vehicle) != null:
		_fire_timer = FIRE_COOLDOWN


func _on_vehicle_destroyed(vehicle) -> void:
	if _fire_timer > 0.0:
		return
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if not (vehicle is Node3D):
		return
	# Si ya ardía, el camión de ese incendio va de camino: no duplicamos.
	var health = vehicle.get_node_or_null("VehicleHealth")
	if health != null and health.has_method("is_burning") and health.is_burning():
		return
	var position3: Vector3 = (vehicle as Node3D).global_position
	if dispatch_fire_truck(position3) != null:
		_fire_timer = FIRE_COOLDOWN


## Busca un punto de calzada a 30-45 m del incidente, si falla, usa un desvío.
func _spawn_position_near(base: Vector3) -> Vector3:
	if not is_inside_tree():
		return _dry_crossing(base, false)
	var space := get_world_3d().direct_space_state
	for _attempt in 6:
		var angle := randf_range(-PI, PI)
		var distance := randf_range(SPAWN_MIN_DIST, SPAWN_MAX_DIST)
		var candidate: Vector3 = base \
			+ Vector3(cos(angle), 0.0, sin(angle)) * distance
		# La lámina del puerto no tiene suelo: descartar antes de lanzar el rayo.
		if CityConfig.over_water(candidate, HARBOR_MARGIN):
			continue
		var query := PhysicsRayQueryParameters3D.create(
			candidate + Vector3.UP * 25.0, candidate + Vector3.DOWN * 25.0)
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var ground: Vector3 = hit["position"]
		# Descartar tejados, estructuras altas y agua: buscamos calzada seca.
		if absf(ground.y - base.y) < 3.0 \
				and not CityConfig.over_water(ground, HARBOR_MARGIN):
			return ground
	return _dry_crossing(base, true)


## Cruce seco más cercano, con raycast confirma que hay suelo de calzada.
func _dry_crossing(base: Vector3, use_raycast: bool) -> Vector3:
	var dry: Array[Vector3] = []
	for point in RoadGraph.crossings():
		if not CityConfig.over_water(point, HARBOR_MARGIN):
			dry.append(point)
	if dry.is_empty():
		return base
	dry.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(base) < b.distance_squared_to(base))
	if not use_raycast:
		return dry[0]
	var space := get_world_3d().direct_space_state
	for i in mini(dry.size(), FALLBACK_PROBES):
		var point: Vector3 = dry[i]
		var query := PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 5.0, point + Vector3.DOWN * 10.0)
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var ground: Vector3 = hit["position"]
		if absf(ground.y - base.y) < 3.0 \
				and not CityConfig.over_water(ground, HARBOR_MARGIN):
			return ground
	return dry[0]


func _cleanup() -> void:
	var alive: Array = []
	for unit in _ambulances:
		if is_instance_valid(unit):
			alive.append(unit)
	_ambulances = alive
	alive = []
	for unit in _fire_trucks:
		if is_instance_valid(unit):
			alive.append(unit)
	_fire_trucks = alive
