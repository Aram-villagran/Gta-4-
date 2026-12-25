extends RefCounted
## Subida y bajada del jugador en un vehículo, en funciones estáticas que
## comparten game_manager, VehicleBoarding y TrafficVehicle:
## - can_board: solo coches vivos, en escena, sin chatarra ni conductor.
## - take/release: activan y sueltan `controlled` solo si el vehículo lo tiene
##   (sirve igual para un sedán, un coche civil con caja de cambios o un
##   patrullero sin drivetrain) y dejan motor y freno en un estado limpio.
## - parked: un coche civil robado queda aparcado con freno de mano al bajar, en
##   vez de que su IA de tráfico se lo lleve sin conductor.
## - store: guarda el coche congelado en un garaje, a salvo del reciclado.
## - exit_side: baja por la puerta del conductor salvo que esté tapada.

## Freno con el que queda un coche al bajarse el jugador.
const PARK_BRAKE := 800.0
## Meta de los coches de atrezo (parrilla de carrera, control policial): los mueve
## o libera su dueño, así que un jugador al volante quedaría colgado.
const SCENERY := &"scenery"
## Meta con la posición donde se aparcó un coche civil robado.
const PARKED := &"parked"
## Si el coche aparece lejos de donde se aparcó (reciclado), vuelve al tráfico.
const PARK_DRIFT := 30.0
## Por debajo de esta rapidez el freno de VehicleBody3D no detiene el coche: la
## velocidad cambia de signo en cada tick y el coche repta hasta 19 m por minuto.
const PARK_HOLD := 1.5
## Puerta del conductor (izquierda) a ras de suelo, en coordenadas del coche.
const DOOR_PROBE := Vector3(-1.58, 1.0, 0.42)
const DOOR_RADIUS := 0.35
## Mundo y vehículos tapan la puerta.
const DOOR_MASK := 1 | 2


## ¿Se puede subir el jugador a este vehículo ahora mismo? Rechaza cualquiera
## que no exponga ningún soporte de control jugable (`controlled`,
## `VehicleHealth` o `speed_kmh()`), como el blindado policial: sin esto el
## jugador queda con el prompt de abordaje puesto y el HUD lanza errores al
## pulsar E (GD-1).
static func can_board(vehicle) -> bool:
	if not is_instance_valid(vehicle) or not (vehicle is VehicleBody3D) or not vehicle.is_inside_tree():
		return false
	if vehicle.is_in_group(&"wrecks") or vehicle.is_in_group(&"player_vehicle"):
		return false
	if vehicle.has_meta(SCENERY):
		return false
	var salud = vehicle.get_node_or_null(^"VehicleHealth")
	if vehicle.get(&"controlled") == null and salud == null and not vehicle.has_method(&"speed_kmh"):
		return false
	return salud == null or salud.get(&"health") == null or float(salud.get(&"health")) > 0.0


## El jugador toma el volante: la IA (si la hay) cede y el coche arranca libre.
static func take(vehicle) -> void:
	# Con controlled = true el coche deja de llamar a PhysicsBubble.tick():
	# si estaba congelado lejos del foco, se quedaría así para siempre.
	PhysicsBubble.release(vehicle)
	# El coche guardado en el piso franco lo congela el refugio, no la burbuja.
	vehicle.freeze = false
	if vehicle.get(&"controlled") != null:
		vehicle.controlled = true
	vehicle.engine_force = 0.0
	vehicle.brake = 0.0
	if vehicle.has_meta(PARKED):
		vehicle.remove_meta(PARKED)
		vehicle.add_to_group(&"traffic")  # store() lo había sacado
	vehicle.add_to_group(&"player_vehicle")


## El jugador suelta el volante: sin motor, con freno y, si era tráfico, aparcado.
static func release(vehicle, brake := PARK_BRAKE) -> void:
	vehicle.remove_from_group(&"player_vehicle")
	if vehicle.get(&"controlled") != null:
		vehicle.controlled = false
	vehicle.engine_force = 0.0
	vehicle.brake = brake
	if vehicle.is_in_group(&"traffic") and not vehicle.is_in_group(&"wrecks"):
		vehicle.set_meta(PARKED, vehicle.global_position)


## Guarda el coche en un garaje hasta que take() lo saque. Fuera del grupo del
## tráfico ni el director ni la burbuja lo mueven. Congelado en cinemático y con
## las ruedas en el suelo daría rpm NaN: el tráfico llega aquí con ese modo puesto.
static func store(vehicle) -> void:
	release(vehicle)
	vehicle.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	vehicle.freeze = true
	vehicle.remove_from_group(&"traffic")


## Tick del coche civil aparcado: true mientras deba seguir quieto. Lo suelta
## cuando el jugador se aleja más que `release_distance` (para que el tráfico
## lo recicle) o si otro sistema ya lo movió lejos de donde se aparcó.
static func parked(car: VehicleBody3D, player: Node3D, release_distance: float) -> bool:
	if not car.is_in_group(&"traffic"):
		return true  # guardado con store(): no se recicla
	var spot: Vector3 = car.get_meta(PARKED, car.global_position)
	# En planta: los interiores están 200 m por debajo de su fachada, y entrar en
	# uno no es alejarse del coche.
	var gap := player.global_position - car.global_position if player != null else Vector3.ZERO
	gap.y = 0.0
	if car.global_position.distance_to(spot) > PARK_DRIFT or gap.length() > release_distance:
		car.remove_meta(PARKED)
		return false
	car.engine_force = 0.0
	car.brake = PARK_BRAKE
	if car.linear_velocity.length() < PARK_HOLD:
		car.linear_velocity = Vector3(0.0, car.linear_velocity.y, 0.0)
	return true


## Lado de salida: 1 = puerta del conductor (izquierda), -1 = derecha. Solo se
## cambia si la izquierda está tapada y la derecha libre.
static func exit_side(vehicle: VehicleBody3D, player: CollisionObject3D) -> float:
	if not is_instance_valid(vehicle) or not vehicle.is_inside_tree():
		return 1.0
	var espacio := vehicle.get_world_3d().direct_space_state
	var forma := SphereShape3D.new()
	forma.radius = DOOR_RADIUS
	var consulta := PhysicsShapeQueryParameters3D.new()
	consulta.shape = forma
	consulta.collision_mask = DOOR_MASK
	consulta.exclude = [vehicle.get_rid()] if player == null else [vehicle.get_rid(), player.get_rid()]
	for signo in [1.0, -1.0]:
		var punto := Vector3(DOOR_PROBE.x * signo, DOOR_PROBE.y, DOOR_PROBE.z)
		consulta.transform = Transform3D(Basis(), vehicle.to_global(punto))
		if espacio.intersect_shape(consulta, 1).is_empty():
			return signo
	return 1.0
