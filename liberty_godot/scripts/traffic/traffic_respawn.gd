extends RefCounted
## Recoloca un vehículo de tráfico lejos del jugador para reciclarlo sin
## destruirlo. Se usa desde scripts/traffic/traffic_vehicle.gd.

const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")


static func recycle(vehicle, waypoint: Vector3) -> bool:
	var spawn_pos := TrafficAI.find_spawn(vehicle.get_world_3d().direct_space_state, waypoint)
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
	return true
