extends RefCounted
## Movimiento de las entidades que sim_director.gd lleva sin su script: aparcar,
## conservar el rumbo, avanzar por pasos y devolverlas a la física. Estático y
## sin estado propio: todo vive en `est`.
const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
const Estado := preload("res://scripts/world/sim_vehicle_state.gd")
## Fuerza de freno con la que se deja quieto un vehículo sin física.
const FRENO_APARCADO := 40.0
const VELOCIDAD_CAMINAR := 2.2
const VELOCIDAD_HUIR := 6.5


## Aparca sin `freeze` (produce NaN): frena cada rueda y anula el motor. Sin
## script nadie lee el SensorCenter: se apaga (traffic_vehicle lo reenciende).
static func aparcar(entidad: Node3D, est: Dictionary) -> void:
	if not (entidad is VehicleBody3D):
		return
	(entidad as VehicleBody3D).engine_force = 0.0
	var sensor := Estado.sensor(entidad, est)
	if sensor != null:
		sensor.enabled = false
	for hijo in entidad.get_children():
		if hijo is VehicleWheel3D:
			(hijo as VehicleWheel3D).engine_force = 0.0
			(hijo as VehicleWheel3D).steering = 0.0
			(hijo as VehicleWheel3D).brake = FRENO_APARCADO


static func soltar(entidad: Node3D) -> void:
	if not (entidad is VehicleBody3D):
		return
	for hijo in entidad.get_children():
		if hijo is VehicleWheel3D:
			(hijo as VehicleWheel3D).brake = 0.0


## Conserva rumbo y velocidad al entrar en un nivel sin física.
static func capturar_rumbo(entidad: Node3D, est: Dictionary) -> void:
	var delante := Estado.rumbo(entidad)
	if String(est["grupo"]) == "pedestrians":
		var vel: Vector3 = (entidad as CharacterBody3D).velocity \
			if entidad is CharacterBody3D else Vector3.ZERO
		if vel.length() < 0.01:
			vel = -entidad.global_transform.basis.z
		vel.y = 0.0
		est["dir"] = vel.normalized() if vel.length() > 0.01 else Vector3.ZERO
		return
	var edge := TrafficAI.edge_state(entidad.global_position, delante)
	var actual := (entidad as VehicleBody3D).linear_velocity.dot(delante) \
		if entidad is VehicleBody3D else 0.0
	var heredada := float(edge.get("speed", 0.0))
	edge["speed"] = actual if actual > 1.0 else (heredada if heredada > 0.0 else 10.0)
	est["edge"] = edge
	est["altura"] = clampf(entidad.global_position.y - CityConfig.ROAD_Y, 0.2, 2.0)


## Devuelve el movimiento a la física sin tocar la posición.
static func reanudar(entidad: Node3D, est: Dictionary) -> void:
	if String(est["grupo"]) == "pedestrians":
		var dir: Vector3 = est.get("dir", Vector3.ZERO)
		var peaton := entidad as CharacterBody3D
		if peaton != null and dir.length() > 0.01:
			var paso := dir * _rapidez(entidad)
			peaton.velocity = Vector3(paso.x, peaton.velocity.y, paso.z)
		return
	var edge: Dictionary = est["edge"]
	var rumbo: Vector3 = edge.get("heading", Vector3.ZERO)
	if not (entidad is VehicleBody3D) or rumbo.length() <= 0.01:
		return
	(entidad as VehicleBody3D).linear_velocity = \
		rumbo.normalized() * float(edge.get("speed", 0.0))
	# Un coche en pánico sigue rígido y frenado aquí fuera: pasar de 0 a la
	# velocidad de crucero en un tick no es un choque.
	var extras := entidad.get_node_or_null(^"VehicleExtras")
	if extras != null:
		extras.call("reset_impact")


static func avanzar(entidad: Node3D, est: Dictionary, grupo: String, paso: float) -> void:
	if grupo == "pedestrians":
		_avanzar_peaton(entidad, est, paso)
		return
	var edge: Dictionary = est["edge"]
	if edge.is_empty():
		edge = TrafficAI.edge_state(entidad.global_position, Estado.rumbo(entidad))
		if float(edge.get("speed", 0.0)) <= 0.0:
			edge["speed"] = 10.0
	edge = TrafficAI.advance_edge_state(edge, paso)
	if float(edge.get("speed", 0.0)) <= 0.0:
		edge = TrafficAI.edge_state(entidad.global_position, Estado.rumbo(entidad))
		edge["speed"] = 10.0
	est["edge"] = edge
	var punto: Vector3 = edge.get("position", entidad.global_position)
	if not punto.is_finite():
		return
	entidad.global_position = Vector3(punto.x, CityConfig.ROAD_Y + float(est["altura"]), punto.z)
	var rumbo: Vector3 = edge.get("heading", Vector3.ZERO)
	if rumbo.length() > 0.01:
		entidad.rotation = Vector3(0.0, atan2(-rumbo.x, -rumbo.z), 0.0)


static func _avanzar_peaton(entidad: Node3D, est: Dictionary, paso: float) -> void:
	var dir: Vector3 = est.get("dir", Vector3.ZERO)
	dir.y = 0.0
	if dir.length() < 0.01:
		dir = -entidad.global_transform.basis.z
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	var destino := entidad.global_position + dir.normalized() * _rapidez(entidad) * paso
	destino.y = entidad.global_position.y
	entidad.global_position = destino
	entidad.rotation.y = atan2(-dir.x, -dir.z)


static func _rapidez(peaton: Node3D) -> float:
	return VELOCIDAD_HUIR if peaton.get("_state") == "flee" else VELOCIDAD_CAMINAR
