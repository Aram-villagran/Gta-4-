extends Node3D
## Director de niveles (SimLevels) sin teletransportar; replica el reciclado sin física.
const Niveles := preload("res://scripts/world/sim_levels.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficAI := preload("res://scripts/traffic/traffic_ai.gd")
const PERIODO := 0.15
## Fuerza de freno con la que se deja quieto un vehículo sin física.
const FRENO_APARCADO := 40.0
const RECICLADO_VEHICULO := 180.0
const RECICLADO_PEATON := 160.0
const VELOCIDAD_CAMINAR := 2.2
const VELOCIDAD_HUIR := 6.5
const ALTURA_VEHICULO := 0.9
const RADIO_SEMAFORO := 14.0
const FRENADA_BRUSCA := 4.0
const UMBRAL_PARADO := 0.3
const TIEMPO_ATASCADO := 4.0
const RETENCION_RECUPERACION := 1.0
const UMBRAL_APROXIMACION := 9.0
const ESTADOS: Array[String] = ["WaitingAtTrafficLight", "ApproachingIntersection",
	"EmergencyBraking", "FollowingVehicle",
	"Stuck", "RecoveringRoute", "Driving"]
var _estados := {}
var _luces: Array[Node3D] = []
var _ciudad: Node = null
var _acumulado := 0.0
var _maximo_salto := 0.0
func _process(delta: float) -> void:
	_acumulado += delta
	if _acumulado < PERIODO: return
	var paso := _acumulado
	_acumulado = 0.0
	_barrer(paso)

## Recalcula ya, sin adelantar relojes ni integrar.
func refresh_now() -> void:
	_acumulado = 0.0
	_barrer(0.0)

## Fija un nivel por el mismo camino de aplicación, sin tocar global_position.
func force_level(entity: Node, level: int) -> void:
	if entity == null or not is_instance_valid(entity) or not (entity is Node3D): return
	var nodo := entity as Node3D
	var est := _estado(nodo.get_instance_id(),
		"pedestrians" if nodo.is_in_group("pedestrians") else "traffic")
	est["forzado"] = clampi(level, Niveles.FULL, Niveles.OUT)
	_cambiar_nivel(nodo, est, int(est["forzado"]))
func tracked_count() -> int:
	var total := 0
	for clave in _estados:
		if is_instance_valid(instance_from_id(int(clave))): total += 1
	return total

## Nivel actual, o -1 si la entidad no se sigue (muerta o conducida).
func level_of(entity: Node) -> int:
	if entity == null or not is_instance_valid(entity): return -1
	return int(_estados.get(entity.get_instance_id(), {}).get("nivel", -1))
func levels() -> Dictionary:
	var conteo := {Niveles.FULL: 0, Niveles.SIMPLIFIED: 0, Niveles.INTERVAL: 0, Niveles.DATA: 0, Niveles.OUT: 0}
	for est in _estados.values():
		var nivel := int(est.get("nivel", Niveles.DATA))
		if conteo.has(nivel): conteo[nivel] = int(conteo[nivel]) + 1
	return conteo
func state_of(vehicle: Node) -> String:
	if vehicle == null or not is_instance_valid(vehicle): return "Driving"
	return String(_estados.get(vehicle.get_instance_id(), {}).get("state", "Driving"))
func states_summary() -> Dictionary:
	var resumen := {}
	for nombre in ESTADOS: resumen[nombre] = 0
	for est in _estados.values():
		var clave := String(est.get("state", "Driving"))
		if String(est.get("grupo", "")) == "traffic": resumen[clave] = int(resumen.get(clave, 0)) + 1
	return resumen
func max_transition_jump() -> float:
	return _maximo_salto
func last_transition_jump(entity: Node) -> float:
	if entity == null or not is_instance_valid(entity): return 0.0
	return float(_estados.get(entity.get_instance_id(), {}).get("last_jump", 0.0))
func _barrer(paso: float) -> void:
	var camara: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var jugador := get_tree().get_first_node_in_group("player")
	var referencia := (jugador as Node3D).global_position if jugador is Node3D \
		else (camara.global_position if camara != null else Vector3.ZERO)
	_luces.clear()
	for luz in get_tree().get_nodes_in_group("traffic_lights"):
		if luz is Node3D and luz.has_method("is_red_for"): _luces.append(luz as Node3D)
	var vistos := {}
	for grupo in ["pedestrians", "traffic"]:
		for nodo in get_tree().get_nodes_in_group(grupo):
			_procesar(nodo, grupo, referencia, camara, paso, vistos)
	_purgar(vistos)
func _procesar(nodo: Node, grupo: String, referencia: Vector3,
		camara: Camera3D, paso: float, vistos: Dictionary) -> void:
	if not is_instance_valid(nodo) or not (nodo is Node3D): return
	var entidad := nodo as Node3D; var id := entidad.get_instance_id()
	if vistos.has(id) or _omitir(nodo, grupo): return
	# Fuera del mapa solo hay objetos de prueba: el director no los gestiona.
	var pos := entidad.global_position
	if not CityConfig.inside_map(pos): return
	vistos[id] = true; var est := _estado(id, grupo)
	var nivel := Niveles.level_for(pos.distance_to(referencia), Niveles.is_visible(camara, pos), _en_chunk_activo(pos))
	if est.has("forzado"): nivel = int(est["forzado"])
	elif nivel == Niveles.OUT and Niveles.is_visible(camara, pos): nivel = Niveles.DATA
	if nivel != int(est["nivel"]): _cambiar_nivel(entidad, est, nivel)
	elif paso > 0.0: _mantener(entidad, est, paso, pos.distance_to(referencia), grupo)

## Peatones muertos o en el suelo y vehículos con el jugador al mando no se tocan.
func _omitir(nodo: Node, grupo: String) -> bool:
	if grupo != "pedestrians": return bool(nodo.get("controlled"))
	if nodo.has_method("get_state"):
		var estado := String(nodo.call("get_state"))
		return estado == "dead" or estado == "downed"
	return false
func _en_chunk_activo(pos: Vector3) -> bool:
	var clave := CityConfig.chunk_at(pos)
	if CityConfig.is_core(clave.x, clave.y): return true
	if _ciudad == null or not is_instance_valid(_ciudad):
		_ciudad = get_parent().get_node_or_null("CityStreaming") if get_parent() != null else null
		if _ciudad == null and is_inside_tree(): _ciudad = get_tree().root.find_child("CityStreaming", true, false)
	if _ciudad == null or not _ciudad.has_method("has_chunk"): return true
	return bool(_ciudad.call("has_chunk", clave.x, clave.y))
func _estado(id: int, grupo: String) -> Dictionary:
	if _estados.has(id):
		_estados[id]["grupo"] = grupo
		return _estados[id]
	var est := {"nivel": -1, "grupo": grupo, "fisica": false, "acc": 0.0, "dir": Vector3.ZERO,
		"edge": {}, "altura": ALTURA_VEHICULO, "state": "Driving" if grupo == "traffic" else "",
		"speed_guardada": -1.0, "speed_old": 0.0, "speed_prev": 0.0, "stuck": 0.0, "recover": 0.0, "last_jump": 0.0}
	_estados[id] = est
	return est
func _cambiar_nivel(entidad: Node3D, est: Dictionary, nivel: int) -> void:
	var antes := entidad.global_position; var anterior := int(est["nivel"])
	if anterior == Niveles.OUT and nivel != Niveles.OUT: entidad.visible = true
	if nivel == Niveles.FULL or nivel == Niveles.SIMPLIFIED:
		_soltar_vehiculo(entidad); _reanudar(entidad, est)
		entidad.set_physics_process(true)
		est["fisica"] = false; est["edge"] = {}; est["dir"] = Vector3.ZERO; est["acc"] = 0.0
	else:
		if nivel != Niveles.OUT and anterior != Niveles.INTERVAL and anterior != Niveles.DATA:
			_capturar_rumbo(entidad, est)
		entidad.set_physics_process(false); _restaurar_velocidad_ia(entidad, est)
		_aparcar_vehiculo(entidad)
		est["fisica"] = true; est["acc"] = 0.0; est["recover"] = 0.0; est["stuck"] = 0.0
		if nivel == Niveles.OUT:
			entidad.visible = false; est["edge"] = {}; est["dir"] = Vector3.ZERO
	est["nivel"] = nivel; est["last_jump"] = antes.distance_to(entidad.global_position)
	_maximo_salto = maxf(_maximo_salto, float(est["last_jump"]))

## Aparca sin `freeze` (produce NaN): frena cada rueda y anula el motor.
func _aparcar_vehiculo(entidad: Node3D) -> void:
	if not (entidad is VehicleBody3D): return
	(entidad as VehicleBody3D).engine_force = 0.0
	for hijo in entidad.get_children():
		if hijo is VehicleWheel3D:
			(hijo as VehicleWheel3D).engine_force = 0.0
			(hijo as VehicleWheel3D).steering = 0.0
			(hijo as VehicleWheel3D).brake = FRENO_APARCADO

func _soltar_vehiculo(entidad: Node3D) -> void:
	if not (entidad is VehicleBody3D): return
	for hijo in entidad.get_children():
		if hijo is VehicleWheel3D: (hijo as VehicleWheel3D).brake = 0.0

## Conserva rumbo y velocidad al entrar en un nivel sin física.
func _capturar_rumbo(entidad: Node3D, est: Dictionary) -> void:
	if String(est["grupo"]) == "pedestrians":
		var vel: Vector3 = (entidad as CharacterBody3D).velocity \
			if entidad is CharacterBody3D else Vector3.ZERO
		if vel.length() < 0.01: vel = entidad.global_transform.basis.z
		vel.y = 0.0
		est["dir"] = vel.normalized() if vel.length() > 0.01 else Vector3.ZERO
		return
	var edge := TrafficAI.edge_state(entidad.global_position, _rumbo(entidad))
	var actual := (entidad as VehicleBody3D).linear_velocity.dot(_rumbo(entidad)) if entidad is VehicleBody3D else 0.0
	var heredada := float(edge.get("speed", 0.0)); edge["speed"] = actual if actual > 1.0 else (heredada if heredada > 0.0 else 10.0)
	est["edge"] = edge; est["altura"] = clampf(entidad.global_position.y - CityConfig.ROAD_Y, 0.2, 2.0)

## Devuelve el movimiento a la física sin tocar la posición.
func _reanudar(entidad: Node3D, est: Dictionary) -> void:
	if String(est["grupo"]) == "pedestrians":
		var dir: Vector3 = est.get("dir", Vector3.ZERO)
		if entidad is CharacterBody3D and dir.length() > 0.01:
			var rapidez := VELOCIDAD_HUIR if entidad.get("_state") == "flee" else VELOCIDAD_CAMINAR
			(entidad as CharacterBody3D).velocity = Vector3(dir.x * rapidez, (entidad as CharacterBody3D).velocity.y, dir.z * rapidez)
		return
	var edge: Dictionary = est.get("edge", {}); var rumbo: Vector3 = edge.get("heading", Vector3.ZERO) if not edge.is_empty() else Vector3.ZERO
	if entidad is VehicleBody3D and rumbo.length() > 0.01:
		(entidad as VehicleBody3D).linear_velocity = rumbo.normalized() * float(edge.get("speed", 0.0))
func _mantener(entidad: Node3D, est: Dictionary, paso: float,
		distancia: float, grupo: String) -> void:
	var nivel := int(est["nivel"])
	if nivel != Niveles.FULL and nivel != Niveles.SIMPLIFIED and grupo == "traffic": est["state"] = "Driving"
	if nivel == Niveles.OUT:
		_revisar_reciclado(entidad, est, grupo, distancia)
		return
	if nivel == Niveles.FULL or nivel == Niveles.SIMPLIFIED:
		if grupo == "traffic": _actualizar_estado_vehiculo(entidad, est, _revisar_semaforos(entidad, est), paso)
		return
	if _revisar_reciclado(entidad, est, grupo, distancia): return
	est["acc"] = float(est["acc"]) + paso
	var intervalo := Niveles.interval_for(nivel)
	if intervalo <= 0.0 or float(est["acc"]) < intervalo: return
	est["acc"] = float(est["acc"]) - intervalo
	_avanzar(entidad, est, grupo, intervalo)

## Sin física, el reciclado de los scripts congelados no correría nunca.
func _revisar_reciclado(entidad: Node3D, est: Dictionary, grupo: String,
		distancia: float) -> bool:
	var limite := RECICLADO_PEATON if grupo == "pedestrians" else RECICLADO_VEHICULO
	if distancia <= limite: return false
	est["edge"] = {}; est["dir"] = Vector3.ZERO; est["acc"] = 0.0
	if entidad.has_method("_recycle"): entidad.call("_recycle")
	else: entidad.queue_free()
	return true
func _avanzar(entidad: Node3D, est: Dictionary, grupo: String, paso: float) -> void:
	if grupo == "pedestrians":
		var dir: Vector3 = est.get("dir", Vector3.ZERO); dir.y = 0.0
		if dir.length() < 0.01: dir = entidad.global_transform.basis.z
		dir.y = 0.0
		if dir.length() < 0.01: return
		var rapidez := VELOCIDAD_HUIR if entidad.get("_state") == "flee" else VELOCIDAD_CAMINAR
		var destino := entidad.global_position + dir.normalized() * rapidez * paso
		destino.y = entidad.global_position.y; entidad.global_position = destino
		entidad.rotation.y = atan2(dir.x, dir.z)
		return
	var edge: Dictionary = est.get("edge", {})
	if edge.is_empty():
		edge = TrafficAI.edge_state(entidad.global_position, _rumbo(entidad))
		if float(edge.get("speed", 0.0)) <= 0.0: edge["speed"] = 10.0
	edge = TrafficAI.advance_edge_state(edge, paso)
	if float(edge.get("speed", 0.0)) <= 0.0:
		edge = TrafficAI.edge_state(entidad.global_position, _rumbo(entidad)); edge["speed"] = 10.0
	est["edge"] = edge
	var punto: Vector3 = edge.get("position", entidad.global_position)
	if not punto.is_finite(): return
	entidad.global_position = Vector3(punto.x, CityConfig.ROAD_Y + float(est.get("altura", ALTURA_VEHICULO)), punto.z)
	var rumbo: Vector3 = edge.get("heading", Vector3.ZERO)
	if rumbo.length() > 0.01: entidad.rotation = Vector3(0.0, atan2(-rumbo.x, -rumbo.z), 0.0)

## Semáforo rojo a menos de 14 m: velocidad objetivo a 0 hasta pasar o verde.
func _revisar_semaforos(entidad: Node3D, est: Dictionary) -> bool:
	var rojo := false
	if not _luces.is_empty() and entidad.get("ai_target_speed") != null:
		var rumbo := _rumbo(entidad)
		for luz in _luces:
			if is_instance_valid(luz) and luz.global_position.distance_squared_to(entidad.global_position) \
					<= RADIO_SEMAFORO * RADIO_SEMAFORO and bool(luz.call("is_red_for", rumbo)):
				rojo = true; break
	if rojo and float(est["speed_guardada"]) < 0.0:
		est["speed_guardada"] = float(entidad.get("ai_target_speed")); entidad.set("ai_target_speed", 0.0)
	elif not rojo and float(est["speed_guardada"]) >= 0.0: _restaurar_velocidad_ia(entidad, est)
	return rojo
func _restaurar_velocidad_ia(entidad: Node3D, est: Dictionary) -> void:
	if float(est.get("speed_guardada", -1.0)) < 0.0: return
	if entidad.get("ai_target_speed") != null:
		entidad.set("ai_target_speed", float(est["speed_guardada"]))
	est["speed_guardada"] = -1.0
func _actualizar_estado_vehiculo(entidad: Node3D, est: Dictionary,
		rojo: bool, paso: float) -> void:
	var rapidez := _rapidez(entidad)
	var viejo := float(est.get("speed_old", rapidez))
	est["speed_old"] = float(est.get("speed_prev", rapidez)); est["speed_prev"] = rapidez
	var sensor := entidad.get_node_or_null("SensorCenter") as RayCast3D; var chocado = sensor.get_collider() if sensor != null and sensor.is_colliding() else null
	var siguiendo: bool = chocado != null \
		and (chocado.is_in_group("vehicles") or chocado.is_in_group("traffic"))
	var cerca := TrafficAI.near_intersection(entidad.global_position); var estado := "Driving"
	if float(est["recover"]) > 0.0:
		est["recover"] = maxf(0.0, float(est["recover"]) - paso); estado = "RecoveringRoute"
	elif viejo - rapidez > FRENADA_BRUSCA: estado = "EmergencyBraking"
	elif rojo and rapidez < UMBRAL_PARADO: estado = "WaitingAtTrafficLight"
	elif siguiendo: estado = "FollowingVehicle"
	elif cerca and (bool(entidad.get("_braking")) or rapidez < UMBRAL_APROXIMACION):
		estado = "ApproachingIntersection"
	else:
		var parado := rapidez < UMBRAL_PARADO and not rojo
		est["stuck"] = float(est["stuck"]) + paso if parado else 0.0
		if float(est["stuck"]) >= TIEMPO_ATASCADO:
			if entidad.has_method("_pick_random_waypoint"):
				entidad.call("_pick_random_waypoint"); est["recover"] = RETENCION_RECUPERACION
				est["stuck"] = 0.0; estado = "RecoveringRoute"
			else: estado = "Stuck"
		else: estado = "Driving"
	est["state"] = estado
func _purgar(vistos: Dictionary) -> void:
	for id in _estados.keys():
		if vistos.has(id) and is_instance_valid(instance_from_id(int(id))): continue
		var est: Dictionary = _estados[id]; var nodo := instance_from_id(id) as Node3D
		if nodo != null:
			if bool(est.get("fisica", false)):
				nodo.set_physics_process(true); nodo.visible = true; _soltar_vehiculo(nodo)
			_restaurar_velocidad_ia(nodo, est)
		_estados.erase(id)
func _rumbo(entidad: Node3D) -> Vector3:
	var delante := -entidad.global_transform.basis.z; delante.y = 0.0
	return delante.normalized() if delante.length() > 0.01 else Vector3(0, 0, -1)
func _rapidez(entidad: Node3D) -> float:
	var vel := Vector3.ZERO
	if entidad is VehicleBody3D: vel = (entidad as VehicleBody3D).linear_velocity
	elif entidad is CharacterBody3D: vel = (entidad as CharacterBody3D).velocity
	return Vector2(vel.x, vel.z).length()
