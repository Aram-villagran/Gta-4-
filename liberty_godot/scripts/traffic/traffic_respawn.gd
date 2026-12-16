extends RefCounted
## Recoloca un vehículo de tráfico lejos del jugador para reciclarlo sin
## destruirlo. Se usa desde scripts/traffic/traffic_vehicle.gd.

const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")

## Margen de seguridad alrededor de la lámina del puerto.
const HARBOR_MARGIN := 4.0
## Intentos aleatorios antes de caer al cruce seco más cercano.
const SPAWN_ATTEMPTS := 3
## Cruces secos cuyo suelo se comprueba al buscar el respaldo.
const FALLBACK_PROBES := 12


static func recycle(vehicle, waypoint: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = vehicle.get_world_3d().direct_space_state
	var spawn_pos := _find_spawn(space_state, waypoint)
	if spawn_pos == Vector3.ZERO:
		return false
	vehicle.global_position = spawn_pos
	vehicle.global_rotation = Vector3(0.0, randf_range(-PI, PI), 0.0)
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
	return true


## Pide el hueco a TrafficAI y descarta los que caen sobre la bahía del puerto.
static func _find_spawn(space_state: PhysicsDirectSpaceState3D,
		waypoint: Vector3) -> Vector3:
	for _attempt in SPAWN_ATTEMPTS:
		var candidate := TrafficAI.find_spawn(space_state, waypoint)
		if candidate == Vector3.ZERO:
			continue
		if not over_harbor_water(candidate):
			return candidate
	return _dry_crossing(space_state, waypoint)


## ¿El punto cae sobre la lámina sin colisión (x 330..470, |z| <= 110)?
static func over_harbor_water(position3: Vector3) -> bool:
	return position3.x >= CityConfig.HARBOR_WATER_X - HARBOR_MARGIN \
		and position3.x <= CityConfig.HARBOR_MAX_X + HARBOR_MARGIN \
		and absf(position3.z) <= CityConfig.HARBOR_HALF_Z + HARBOR_MARGIN


## Cruce seco más cercano con suelo confirmado; evita dejar el coche sin
## reciclar cuando todos los intentos aleatorios caen en el agua.
static func _dry_crossing(space_state: PhysicsDirectSpaceState3D,
		waypoint: Vector3) -> Vector3:
	var dry: Array[Vector3] = []
	for point in CityConfig.crossings():
		if not over_harbor_water(point):
			dry.append(point)
	dry.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(waypoint) < b.distance_squared_to(waypoint))
	for i in mini(dry.size(), FALLBACK_PROBES):
		var point := dry[i]
		var query := PhysicsRayQueryParameters3D.create(
			point + Vector3(0, 5, 0), point + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			return result.position + Vector3(0, 1.0, 0)
	return Vector3.ZERO
