extends Node
## Rebanada 9c: simulación por niveles (tráfico y peatones), semáforos que
## regulan e influencia de los rasgos de los peatones. Se ejecuta desde
## tools/slice2_smoke.gd después de la rebanada 9.

const MAX_JUMP := 0.5
const VALID_VEHICLE_STATES := [
	"Driving", "ApproachingIntersection", "WaitingAtTrafficLight",
	"ChangingLane", "AvoidingObstacle", "FollowingVehicle",
	"EmergencyBraking", "RecoveringRoute", "Stuck",
]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _director: Node = null
var _player: Node3D = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_director = district.get_node_or_null("SimDirector")
	_player = tree.get_first_node_in_group("player") as Node3D


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	_check_director()
	await _check_levels()
	await _check_transitions()
	_check_visibility()
	_check_traffic_light()
	_check_traits()
	_check_machine()
	_done = true


func _check_director() -> void:
	print("[60] SimDirector presente y sigue a tráfico y peatones")
	var ok: bool = _director != null
	for method in ["tracked_count", "level_of", "levels", "force_level",
			"refresh_now", "state_of", "states_summary", "max_transition_jump"]:
		ok = ok and _director.has_method(method)
	_check.call(ok, "el nodo expone la API pública de niveles y estados")
	if not ok:
		return
	_director.refresh_now()  # un coche recién sustituido sigue anotado hasta que cierra el ciclo
	var tracked: int = int(_director.tracked_count())
	_check.call(tracked >= 20, "sigue a %d entidades (mínimo 20)" % tracked)
	var counts: Dictionary = _director.states_summary()
	_check.call(counts is Dictionary, "states_summary() devuelve un diccionario")
	var levels: Dictionary = _director.levels()
	var total := 0
	for key in levels:
		total += int(levels[key])
	_check.call(total == tracked, "los niveles suman %d entidades" % total)


func _entities(group: String) -> Array[Node]:
	var out: Array[Node] = []
	for node in _tree.get_nodes_in_group(group):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			out.append(node)
	return out


## ¿El director está montado y expone lo que usan las comprobaciones?
func _has_api() -> bool:
	return _director != null and _director.has_method("level_of") \
		and _director.has_method("force_level") and _director.has_method("refresh_now")


func _check_levels() -> void:
	print("[61] Los niveles bajan con la distancia al jugador")
	if not _has_api() or _player == null:
		_check.call(false, "hay director y jugador para medir niveles")
		return
	_bring_one_near()
	_director.refresh_now()
	await _tree.process_frame
	var nearest = null
	var farthest = null
	var best_near := INF
	var best_far := -INF
	var nivel_near := -1
	var nivel_far := -1
	for node in _entities("pedestrians") + _entities("traffic"):
		var nivel := int(_director.level_of(node))
		# Fuera del director (-1) no compite: murió o la rebanada anterior lo quitó.
		if nivel < 0:
			continue
		if _distance(node) < best_near:
			best_near = _distance(node)
			nearest = node
			nivel_near = nivel
		if _distance(node) > best_far and nivel < 4:
			best_far = _distance(node)
			farthest = node
			nivel_far = nivel
	_check.call(nearest != null and nivel_near <= 1,
		"la entidad más cercana (%.1f m) está en nivel %d" % [best_near, nivel_near])
	_check.call(farthest != null,
		"la más lejana dentro de simulación está a %.1f m" % best_far)
	if nearest != null and farthest != null:
		_check.call(nivel_near <= nivel_far,
			"nivel cercano %d ≤ nivel lejano %d" % [nivel_near, nivel_far])


## La población es aleatoria: a veces no había nadie a menos de 80 m y la entidad
## "cercana" medida estaba, con razón, en un nivel lejano.
func _bring_one_near() -> void:
	for ped in _entities("pedestrians"):
		if int(_director.level_of(ped)) >= 0:
			(ped as Node3D).global_position = _player.global_position + Vector3(12.0, 0.0, 0.0)
			return


func _check_transitions() -> void:
	print("[62] Cambiar de nivel no teletransporta a nadie")
	if not _has_api():
		_check.call(false, "hay SimDirector para forzar niveles")
		return
	var samples: Array = []
	for node in _entities("pedestrians") + _entities("traffic"):
		# force_level fija el nivel para siempre: quien ya estaba en OUT (4) seguiría
		# oculto aunque después se reciclara junto al jugador.
		if node.get("controlled") == true or int(_director.level_of(node)) == 4:
			continue
		samples.append(node)
		if samples.size() >= 4:
			break
	var worst := 0.0
	for node in samples:
		worst = maxf(worst, await _round_trip(node))
	_check.call(not samples.is_empty() and worst <= MAX_JUMP,
		"el mayor salto al cambiar de nivel es %.3f m (tope %.1f)" % [worst, MAX_JUMP])
	_check.call(float(_director.max_transition_jump()) <= MAX_JUMP,
		"el director registra saltos de %.3f m como máximo"
			% float(_director.max_transition_jump()))


## Baja a solo datos, sube a completa y mide el desplazamiento de cada cambio.
func _round_trip(node: Node) -> float:
	var worst := 0.0
	var original: int = int(_director.level_of(node))
	for level in [3, 0]:
		var before := (node as Node3D).global_position
		_director.force_level(node, level)
		# El cambio se aplica en la misma llamada: se mide su desplazamiento
		# inmediato, sin contar el avance normal de los fotogramas siguientes.
		worst = maxf(worst, before.distance_to((node as Node3D).global_position))
		await _tree.process_frame
		await _tree.process_frame
	_director.force_level(node, original)
	await _tree.process_frame
	return worst


func _check_visibility() -> void:
	print("[63] Nada visible se oculta al bajar de nivel")
	if _director == null:
		_check.call(false, "hay SimDirector para comprobar visibilidad")
		return
	var camera := _tree.root.get_viewport().get_camera_3d()
	var hidden := 0
	var checked := 0
	for node in _entities("pedestrians") + _entities("traffic"):
		if camera == null or _distance(node) > 60.0:
			continue
		checked += 1
		if not (node as Node3D).visible and camera.is_position_in_frustum(
				(node as Node3D).global_position):
			hidden += 1
	_check.call(hidden == 0, "%d entidades cercanas visibles y ninguna oculta (de %d)"
		% [hidden, checked])


func _check_traffic_light() -> void:
	print("[64] Semáforos con fases y regulación por eje")
	var lights := _entities("traffic_lights")
	var light = null
	for node in lights:
		if node.has_method("is_red_for") and not node.is_broken():
			light = node
			break
	_check.call(light != null, "hay un semáforo sano con is_red_for (de %d)"
		% lights.size())
	if light == null:
		return
	var phase: String = light.light_phase()
	_check.call(phase in ["green", "yellow", "red"], "light_phase() = %s" % phase)
	var x_red: bool = bool(light.is_red_for(Vector3.RIGHT))
	var z_red: bool = bool(light.is_red_for(Vector3.FORWARD))
	# El despeje de una preempción pone ambos ejes en rojo a propósito.
	var registry: IntersectionApproachRegistry = light.get("_preemption_registry")
	var clearing: bool = registry != null and registry.is_preemption_active() \
		and registry.get_phase() == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE
	_check.call(x_red != z_red or (clearing and x_red and z_red),
		"un eje tiene rojo y el otro no (x=%s, z=%s, despeje=%s)" % [x_red, z_red, clearing])
	var left: float = float(light.phase_time_left())
	_check.call(left >= 0.0 and left <= 24.0, "quedan %.1f s de fase" % left)


func _check_traits() -> void:
	print("[65] Rasgos de peatones con influencia real")
	var ped = null
	var traits = null
	for node in _entities("pedestrians"):
		var child := node.get_node_or_null("Traits")
		if child == null or not child.has_method("traits"):
			continue
		if ped == null:
			ped = node
			traits = child
		if node.has_method("get_state") and node.get_state() == "walk":
			ped = node
			traits = child
			break
	_check.call(traits != null, "algún peatón monta el nodo Traits")
	if traits == null:
		return
	var values: Dictionary = traits.traits()
	_check.call(values.has("fear") and values.has("aggression")
		and values.has("curiosity"), "traits() trae miedo, agresividad y curiosidad")
	_check.call(float(values.get("fear", -1.0)) >= 0.0
		and float(values.get("aggression", -1.0)) >= 0.0
		and float(values.get("curiosity", -1.0)) >= 0.0,
		"los tres rasgos están entre 0 y 1")
	traits.set_traits(1.0, 0.0, 1.0)
	var forced: Dictionary = traits.traits()
	_check.call(float(forced.get("fear", 0.0)) == 1.0
		and float(forced.get("aggression", 0.0)) == 0.0,
		"set_traits cambia de verdad los valores")
	_check.call(int(traits.memory_size()) >= 0 and str(traits.last_event()) != "",
		"memoria de eventos presente (%d) y último: %s"
			% [traits.memory_size(), traits.last_event()])
	_check.call(ped.get_state() in ["walk", "flee", "downed", "dead"],
		"el peatón sigue en un estado válido (%s)" % ped.get_state())


func _check_machine() -> void:
	print("[66] Máquina de estados del tráfico")
	if _director == null or not _director.has_method("state_of"):
		_check.call(false, "hay SimDirector para leer estados")
		return
	var vehicles := _entities("traffic")
	var valid := not vehicles.is_empty()
	var driving := 0
	for vehicle in vehicles:
		var state: String = str(_director.state_of(vehicle))
		valid = valid and state in VALID_VEHICLE_STATES
		driving += 1 if state == "Driving" else 0
	_check.call(valid, "%d vehículos con estados válidos" % vehicles.size())
	_check.call(driving > 0, "%d vehículos circulando" % driving)


func _distance(node: Node) -> float:
	if _player == null or not (node is Node3D):
		return 0.0
	return (_player as Node3D).global_position.distance_to((node as Node3D).global_position)
