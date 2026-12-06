extends RefCounted
## Utilidades de navegación del tráfico: waypoints en cruces, detección de
## intersección cercana y búsqueda de un punto libre para reciclar vehículos.

const STREET_X: Array[float] = [-100.0, -50.0, 0.0, 50.0, 100.0]
const STREET_Z: Array[float] = [-75.0, -25.0, 25.0, 75.0]
const TURN_DISTANCE := 12.0


static func pick_waypoint(from: Vector3) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(from) + Time.get_ticks_msec()
	var col := rng.randi_range(0, 3)
	var row := rng.randi_range(0, 2)
	return Vector3(-75.0 + col * 50.0, 0.5, -50.0 + row * 50.0)


static func near_intersection(position3: Vector3) -> bool:
	for sx in STREET_X:
		for sz in STREET_Z:
			if absf(position3.x - sx) < TURN_DISTANCE \
					and absf(position3.z - sz) < TURN_DISTANCE:
				return true
	return false


static func find_spawn(space_state: PhysicsDirectSpaceState3D,
		waypoint: Vector3) -> Vector3:
	for i in 8:
		var angle := randf_range(-PI, PI)
		var dist := randf_range(30.0, 60.0)
		var pos := waypoint + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var query := PhysicsRayQueryParameters3D.create(
			pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			return result.position + Vector3(0, 1.0, 0)
	return Vector3.ZERO
