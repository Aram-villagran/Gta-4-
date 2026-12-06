extends RefCounted
## Utilidades de conducción compartidas por los vehículos con IA
## (tráfico civil y patrullas): frenos, dirección Ackermann, empuje del motor
## y giro visual de las ruedas. Todo son funciones estáticas sin estado.


static func apply_brakes(front_left: VehicleWheel3D, front_right: VehicleWheel3D,
		rear_left: VehicleWheel3D, rear_right: VehicleWheel3D, force: float,
		front_share: float) -> void:
	var front := force * front_share * 0.5
	var rear := force * (1.0 - front_share) * 0.5
	front_left.brake = front
	front_right.brake = front
	rear_left.brake = rear
	rear_right.brake = rear


static func apply_ackermann(front_left: VehicleWheel3D, front_right: VehicleWheel3D,
		angle: float, wheelbase: float, track_width: float) -> void:
	if absf(angle) < 0.001:
		front_left.steering = 0.0
		front_right.steering = 0.0
		return
	var radius := wheelbase / tan(absf(angle))
	var inner := atan(wheelbase / maxf(radius - track_width * 0.5, 0.5))
	var outer := atan(wheelbase / (radius + track_width * 0.5))
	if angle > 0.0:
		front_left.steering = inner
		front_right.steering = outer
	else:
		front_left.steering = -outer
		front_right.steering = -inner


static func steer_fade(forward_speed: float, fade_speed: float, fade_min: float) -> float:
	return clampf(1.0 - absf(forward_speed) / fade_speed, fade_min, 1.0)


static func spin_tires(tires: Array[MeshInstance3D], forward_speed: float,
		radius: float, delta: float) -> void:
	var spin := forward_speed / radius * delta
	for tire in tires:
		tire.rotate_object_local(Vector3.UP, spin)


static func engine_force(drivetrain, wheel_radius: float, factor: float,
		max_force: float) -> float:
	var force: float = drivetrain.wheel_torque / (wheel_radius * 2.0) * factor
	return clampf(force, 0.0, max_force)
