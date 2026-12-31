extends Node
## Rasgos de personalidad y percepción corta de un peatón: miedo, agresividad
## y curiosidad, más una memoria de 8 s de lo visto y oído. Se monta como nodo
## hijo "Traits" (igual que "Roles"), no mueve al peatón ni toca su física.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const MEMORY_TIME := 8.0
const MAX_MEMORY := 12
const THINK_INTERVAL := 0.25

## Percepción: vista, oído y cercanía.
const SIGHT_RANGE := 22.0
const SIGHT_HALF_ANGLE := 60.0  # cono total de 120° delante
const WRECK_HEARING := 35.0
const CLOSE_RANGE := 6.0

## Umbrales de decisión.
const FEAR_HIGH := 0.6
const FEAR_CLOSE_SHOT := 12.0
const CURIOSITY_HIGH := 0.65
const CURIOSITY_RANGE := 14.0
const CURIOSITY_COOLDOWN := 6.0
const AGGRESSION_HIGH := 0.7
const DOWNED_RANGE := 10.0
const REPORT_COOLDOWN := 15.0

const VIOLENT_KINDS := ["shot", "explosion", "wreck"]  # violencia percibida

var _fear := 0.5
var _aggression := 0.5
var _curiosity := 0.5
var _memory: Array[Dictionary] = []
var _last_event := "none"
var _think_timer := randf() * THINK_INTERVAL  # Desfasado: sin esto todos piensan a la vez.
var _last_curiosity := -1000.0
var _last_report := -1000.0
var _seen_before := false
var _close_before := false
var _witness = null


func _ready() -> void:
	var parent = get_parent()
	if parent != null and parent.is_inside_tree() \
			and parent.is_in_group("pedestrians"):
		_roll_traits(parent)
	if not GlobalSignals.shots_fired.is_connected(_on_shots_fired):
		GlobalSignals.shots_fired.connect(_on_shots_fired)
	if not GlobalSignals.explosion.is_connected(_on_explosion):
		GlobalSignals.explosion.connect(_on_explosion)
	if not GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)


func _process(delta: float) -> void:
	_think_timer -= delta
	if _think_timer <= 0.0 and LightFrame.now():
		_think_timer = THINK_INTERVAL
		_think()


func traits() -> Dictionary:
	return {"fear": _fear, "aggression": _aggression, "curiosity": _curiosity}


## Sustituye los rasgos (útil en pruebas), los valores se recortan a 0..1.
func set_traits(fear: float, aggression: float, curiosity: float) -> void:
	_fear = clampf(fear, 0.0, 1.0)
	_aggression = clampf(aggression, 0.0, 1.0)
	_curiosity = clampf(curiosity, 0.0, 1.0)


func last_event() -> String: return _last_event
func memory_size() -> int: return _memory.size()


## Mismo peatón, mismos rasgos: la semilla sale de su posición redondeada.
func _roll_traits(parent) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(parent.global_position.round()))
	_fear = rng.randf()
	_aggression = rng.randf()
	_curiosity = rng.randf()


func _on_shots_fired(position: Vector3, weapon_type: int) -> void:
	_hear("shot", position, AcousticOcclusion.shot_radius(weapon_type))


func _on_explosion(position: Vector3, radius: float, _damage: float) -> void:
	_hear("explosion", position, AcousticOcclusion.blast_radius(radius))


func _on_vehicle_destroyed(vehicle) -> void:
	if not is_instance_valid(vehicle) or not (vehicle is Node3D) \
			or not bool(vehicle.get_meta("player_caused", false)):
		return
	_hear("wreck", (vehicle as Node3D).global_position, WRECK_HEARING)


## Recuerda el suceso solo si el peatón lo oye a esa distancia y tras los muros.
func _hear(kind: String, position3: Vector3, radius: float) -> void:
	var parent := get_parent() as Node3D
	if AcousticOcclusion.ear_hears(parent, position3, radius):
		_remember(kind, position3, parent.global_position.distance_to(position3))


## Guarda el evento con su instante y descarta los que superan el tamaño fijo.
func _remember(kind: String, position3: Vector3, dist: float) -> void:
	_memory.append({"kind": kind, "position": position3,
		"distance": dist, "time": _now()})
	if _memory.size() > MAX_MEMORY:
		_memory.pop_front()
	_last_event = kind


func _purge_memory() -> void:
	var now := _now()
	while not _memory.is_empty() and now - float(_memory[0].get("time", now)) > MEMORY_TIME:
		_memory.pop_front()


func _think() -> void:
	var parent = get_parent()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	_purge_memory()
	if _incapacitated(parent):
		_seen_before = false
		_close_before = false
		return

	var player = _player()
	var seen := _sees_player(parent, player)
	var close := player != null and _flat_distance(parent, player) <= CLOSE_RANGE
	# Vista y cercanía solo generan un recuerdo al empezar a producirse.
	if seen and not _seen_before:
		_remember("sight", player.global_position, _flat_distance(parent, player))
	if close and not _close_before:
		_remember("close", player.global_position, _flat_distance(parent, player))
	_seen_before = seen
	_close_before = close

	_decide_fear(parent)
	_decide_curiosity(parent, player, seen or close)
	_decide_aggression(parent)


## Miedo alto: cualquier violencia recordada basta para huir. Miedo bajo solo
## se rompe con un disparo muy cerca.
func _decide_fear(parent) -> void:
	if _fear > FEAR_HIGH:
		if _has_violent_memory():
			_panic(parent)
		return
	for event in _memory:
		if str(event.get("kind", "")) == "shot" \
				and float(event.get("distance", 999.0)) < FEAR_CLOSE_SHOT:
			_panic(parent)
			return


## Curiosidad alta: si el jugador está quieto y tranquilo cerca, el peatón lo
## toma como destino para girarse hacia él, con un enfriamiento de 6 s.
func _decide_curiosity(parent, player, perceived: bool) -> void:
	if _curiosity <= CURIOSITY_HIGH or player == null or not perceived \
			or not parent.has_method("get_state") or parent.get_state() != "walk" \
			or _flat_distance(parent, player) > CURIOSITY_RANGE \
			or _has_violent_memory() or not _player_is_still(player):
		return
	var now := _now()
	if now - _last_curiosity < CURIOSITY_COOLDOWN:
		return
	_last_curiosity = now
	# No se toca el cuerpo: se le da la posición del jugador como destino y la
	# propia IA del peatón gira hacia ella.
	parent.set("_target_pos", player.global_position)


## Agresividad alta: denuncia ante el WitnessSystem un herido cercano o un
## vehículo destruido percibido, como mucho una vez cada 15 s.
func _decide_aggression(parent) -> void:
	if _aggression <= AGGRESSION_HIGH:
		return
	var crime := _find_crime_scene(parent)
	if crime.is_empty():
		return
	var now := _now()
	if now - _last_report < REPORT_COOLDOWN:
		return
	var witness = _find_witness()
	if witness == null or not witness.has_method("report_crime"):
		return
	if witness.has_method("is_calling") and witness.is_calling():
		return
	_last_report = now
	witness.call("report_crime", crime.get("position", parent.global_position), parent)


func _panic(parent) -> void:
	if parent.has_method("trigger_panic"):
		parent.trigger_panic()


func _player():
	return get_tree().get_first_node_in_group("player") if is_inside_tree() else null


func _sees_player(parent, player) -> bool:
	if player == null or not (player is Node3D):
		return false
	if _flat_distance(parent, player) > SIGHT_RANGE:
		return false
	var to_player: Vector3 = player.global_position - parent.global_position
	to_player.y = 0.0
	var forward: Vector3 = -parent.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001 or to_player.length_squared() < 0.0001:
		return false
	# Cono de 120°: el jugador debe caer a menos de 60° del frente.
	if forward.normalized().dot(to_player.normalized()) \
			< cos(deg_to_rad(SIGHT_HALF_ANGLE)):
		return false
	# Línea de visión en la máscara 1, excluyendo el propio cuerpo del peatón.
	var from: Vector3 = parent.global_position + Vector3(0.0, 1.2, 0.0)
	var to: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [parent.get_rid()])
	var space: PhysicsDirectSpaceState3D = \
		(parent as Node3D).get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == player


func _player_is_still(player) -> bool:
	if player is CharacterBody3D:
		return (player as CharacterBody3D).velocity.length() < 0.6
	return true


func _find_crime_scene(parent) -> Dictionary:
	# Herido a menos de 10 m (vía la grilla de AiScheduler): merece una denuncia.
	for ped in AiScheduler.query_nodes(parent.global_position, DOWNED_RANGE, &"pedestrians"):
		if ped == parent or not is_instance_valid(ped) or not (ped is Node3D):
			continue
		if not ped.has_method("get_state") or ped.get_state() != "downed":
			continue
		if parent.global_position.distance_to(ped.global_position) <= DOWNED_RANGE \
				and bool(ped.get_meta("player_hit", false)):
			return {"kind": "downed", "position": ped.global_position}
	# Vehículo destruido en la memoria reciente (el más nuevo manda).
	for i in range(_memory.size() - 1, -1, -1):
		if str(_memory[i].get("kind", "")) == "wreck":
			return _memory[i]
	return {}


func _find_witness():
	if is_instance_valid(_witness) and _witness.is_inside_tree():
		return _witness
	_witness = _search_witness(get_tree().root) if is_inside_tree() else null
	return _witness


## Busca en el árbol el primer nodo con la interfaz del sistema de testigos.
func _search_witness(node):
	if node != self and node.has_method("report_crime") \
			and node.has_method("is_calling"):
		return node
	for child in node.get_children():
		var found = _search_witness(child)
		if found != null:
			return found
	return null


func _has_violent_memory() -> bool:
	for event in _memory:
		if VIOLENT_KINDS.has(str(event.get("kind", ""))):
			return true
	return false


func _incapacitated(parent) -> bool:
	var state: String = parent.get_state() if parent.has_method("get_state") else ""
	return state == "downed" or state == "dead"


func _flat_distance(a, b) -> float:
	return Vector2(a.global_position.x - b.global_position.x,
		a.global_position.z - b.global_position.z).length()


func _now() -> float: return float(Time.get_ticks_msec()) * 0.001
