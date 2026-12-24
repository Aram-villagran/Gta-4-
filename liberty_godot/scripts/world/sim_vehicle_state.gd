extends RefCounted
## Máquina de estados del tráfico que lleva sim_director.gd: semáforo en rojo,
## frenada brusca, seguimiento por SensorCenter, aproximación a cruce, atasco
## y recuperación de ruta. Estático y sin estado propio: todo vive en `est`.
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
const SENSOR := ^"SensorCenter"
const FRENADA_BRUSCA := 4.0
const UMBRAL_PARADO := 0.3
const TIEMPO_ATASCADO := 4.0
const RETENCION_RECUPERACION := 1.0
const UMBRAL_APROXIMACION := 9.0
## Cola de coches congelados: de centro a centro (el camión mide 6,4 m), medio
## ancho del carril (m) y frenada (m/s²).
const PASO_COLA := 7.0
const CARRIL_COLA := 2.0
const FRENADA_COLA := 3.5


## Límite de velocidad de los semáforos que afectan al coche (regulate en
## traffic_light.gd): se guarda la de crucero y se devuelve al pasar o en verde.
static func revisar_semaforos(entidad: Node3D, est: Dictionary, luces: Array[Node3D]) -> bool:
	if entidad.get("ai_target_speed") == null: return false
	var limite := INF
	var delante := rumbo(entidad)
	for luz in luces:
		if is_instance_valid(luz):
			limite = minf(limite, float(luz.call("regulate", entidad, delante)))
	if limite == INF:
		restaurar_velocidad_ia(entidad, est)
		return false
	if float(est["speed_guardada"]) < 0.0:
		est["speed_guardada"] = float(entidad.get("ai_target_speed"))
	entidad.set("ai_target_speed", minf(limite, float(est["speed_guardada"])))
	return true


static func restaurar_velocidad_ia(entidad: Node3D, est: Dictionary) -> void:
	if float(est["speed_guardada"]) < 0.0: return
	if entidad.get("ai_target_speed") != null:
		entidad.set("ai_target_speed", float(est["speed_guardada"]))
	est["speed_guardada"] = -1.0


## Estado legible del vehículo en FULL/SIMPLIFIED (ver sim_director.ESTADOS).
static func actualizar(entidad: Node3D, est: Dictionary, rojo: bool, paso: float) -> void:
	var v := rapidez(entidad)
	var viejo := float(est["speed_old"])
	est["speed_old"] = float(est["speed_prev"])
	est["speed_prev"] = v
	var ray := sensor(entidad, est)
	# traffic_vehicle lo apaga congelado o parado en cruce: se lanza a mano, un
	# rayo por ciclo del director, para no perder FollowingVehicle.
	if ray != null and not ray.enabled: ray.force_raycast_update()
	var chocado: Object = ray.get_collider() if ray != null and ray.is_colliding() else null
	var siguiendo: bool = chocado != null \
		and (chocado.is_in_group("vehicles") or chocado.is_in_group("traffic"))
	if rojo and entidad.get("freeze") == true: _guardar_cola(entidad)
	var estado := "Driving"
	if float(est["recover"]) > 0.0:
		est["recover"] = maxf(0.0, float(est["recover"]) - paso)
		estado = "RecoveringRoute"
	elif viejo - v > FRENADA_BRUSCA: estado = "EmergencyBraking"
	elif rojo and v < UMBRAL_PARADO: estado = "WaitingAtTrafficLight"
	elif siguiendo: estado = "FollowingVehicle"
	elif TrafficAI.near_intersection(entidad.global_position) \
			and (bool(entidad.get("_braking")) or v < UMBRAL_APROXIMACION):
		estado = "ApproachingIntersection"
	else:
		est["stuck"] = float(est["stuck"]) + paso if v < UMBRAL_PARADO and not rojo else 0.0
		if float(est["stuck"]) >= TIEMPO_ATASCADO:
			if entidad.has_method("_pick_random_waypoint"):
				entidad.call("_pick_random_waypoint")
				est["recover"] = RETENCION_RECUPERACION
				est["stuck"] = 0.0
				estado = "RecoveringRoute"
			else: estado = "Stuck"
	est["state"] = estado


## Congelado, el coche no corre su IA ni choca: sin esto toda la cola se paraba en
## la misma línea, unos dentro de otros. Va por posiciones y no por SensorCenter,
## que pasa por encima de los coches bajos. Los que vienen de frente no cuentan.
## Dos que llegan en el mismo punto exacto se ordenan por id.
static func _guardar_cola(entidad: Node3D) -> void:
	var delante := rumbo(entidad)
	var limite := INF
	for nodo in AiScheduler.nodes(&"vehicles"):
		if not is_instance_valid(nodo): continue
		var otro := nodo as Node3D
		var hasta := otro.global_position - entidad.global_position
		var hueco := hasta.dot(delante)
		var primero := hueco > 0.0 or (hueco == 0.0 and otro.get_instance_id() < entidad.get_instance_id())
		if primero and absf(hasta.x * delante.z - hasta.z * delante.x) < CARRIL_COLA \
				and rumbo(otro).dot(delante) > 0.5:
			limite = minf(limite, sqrt(2.0 * FRENADA_COLA * maxf(hueco - PASO_COLA, 0.0)))
	entidad.set("ai_target_speed", minf(limite, float(entidad.get("ai_target_speed"))))
	imponer_limite(entidad, limite)


## PhysicsBubble frena a los congelados a 4 m/s², tarde para un rojo recién puesto
## o una cola: se les baja la velocidad sin esperar. A los rígidos no les afecta.
static func imponer_limite(entidad: Node3D, limite: float) -> void:
	if entidad.get_meta(PhysicsBubble.META_KIN, false):
		entidad.set_meta(PhysicsBubble.META_SPEED,
			minf(float(entidad.get_meta(PhysicsBubble.META_SPEED, 0.0)), limite))


## SensorCenter cacheado en `est`: un get_node_or_null por entidad, no por visita.
static func sensor(entidad: Node3D, est: Dictionary) -> RayCast3D:
	if not est.has("sensor"): est["sensor"] = entidad.get_node_or_null(SENSOR)
	var nodo: Variant = est["sensor"]
	return nodo as RayCast3D if is_instance_valid(nodo) else null


static func rumbo(entidad: Node3D) -> Vector3:
	var delante := -entidad.global_transform.basis.z
	delante.y = 0.0
	return delante.normalized() if delante.length() > 0.01 else Vector3(0, 0, -1)


static func rapidez(entidad: Node3D) -> float:
	var vel := Vector3.ZERO
	if entidad is VehicleBody3D: vel = (entidad as VehicleBody3D).linear_velocity
	elif entidad is CharacterBody3D: vel = (entidad as CharacterBody3D).velocity
	return Vector2(vel.x, vel.z).length()
