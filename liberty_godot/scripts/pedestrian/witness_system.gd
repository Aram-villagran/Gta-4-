extends Node3D
## Testigos de crimen: un peatón cercano llama al 911, muestra un icono "911"
## sobre la cabeza y, si nadie lo interrumpe, sube el nivel de búsqueda.
## Intimidarlo o derribarlo cancela la llamada.
const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const CALL_TIME := 3.0
const MAX_DISTANCE := 25.0
const CANCEL_DISTANCE := 45.0
const COOLDOWN := 10.0
const POLICE_CLEAR_RADIUS := 60.0
const LOS_MASK := 1
const POLICE_GROUPS := ["police", "police_officers"]
const ICON_OFFSET := Vector3(0.0, 2.2, 0.0)
const ICON_COLOR := Color(1.0, 0.45, 0.1, 1.0)
var _caller = null
var _icon: Label3D = null
var _call_position := Vector3.ZERO
var _call_timer := 0.0
var _cooldown := 0.0
## Carga del incidente en curso: delitos fusionados con ThreatRules.group().
var _loads: Array[float] = []
## Firma del sospechoso al abrir el incidente. No condiciona la fusión: un
## cambio de atuendo no debe ocultar un homicidio con un delito menor.
var _call_signature := ""
## Espejo del estado de reporte pendiente para limpiarlo si falla el despacho.
var _call_state: WitnessCallState = WitnessCallState.new()


func _ready() -> void:
	if not GlobalSignals.civilian_killed.is_connected(_on_civilian_killed):
		GlobalSignals.civilian_killed.connect(_on_civilian_killed)
	if not GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	if not GlobalSignals.pedestrian_down.is_connected(_on_ped_down):
		GlobalSignals.pedestrian_down.connect(_on_ped_down)
	if not GlobalSignals.player_noise.is_connected(_on_player_noise):
		GlobalSignals.player_noise.connect(_on_player_noise)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
		# Delitos ocurridos durante el enfriamiento: al terminar se reportan.
		if _cooldown <= 0.0 and not _loads.is_empty() and not is_calling() \
				and not GlobalSignals.is_player_dead:
			_start_call(null)
	# Un jugador muerto no llama a nadie: se corta la llamada en curso.
	if GlobalSignals.is_player_dead:
		cancel()
		return
	if _caller == null:
		return

	if not _witness_valid(_caller):
		cancel()
		return

	_call_timer -= delta
	if _call_timer <= 0.0:
		_complete_call()


## Inicia una llamada al 911 desde el testigo más cercano al crimen (o desde
## `caller` si se pasa). Devuelve el peatón que llama o null si no procede.
## `already_counted`: el +25 inmediato ya se sumó, la llamada aporta carga 0.
func report_crime(position: Vector3, caller = null, crime := "vehicle_destroyed", already_counted := false) -> Node:
	if not is_inside_tree() or GlobalSignals.is_player_dead:
		return null
	var delta := 0.0 if already_counted else ThreatRules.crime_delta(crime)
	if _loads.is_empty():
		_loads = [delta]
		_call_position = position
		_call_signature = WantedManager.current_signature()
	else:
		_loads.append(delta)
	if is_calling():
		return _caller
	if _cooldown > 0.0:
		return null
	return _start_call(caller)


func is_calling() -> bool:
	return _caller != null and is_instance_valid(_caller) and _call_timer > 0.0


func caller() -> Node:
	if _caller != null and is_instance_valid(_caller):
		return _caller
	return null


func remaining() -> float:
	if not is_calling():
		return 0.0
	return maxf(_call_timer, 0.0)


func cancel() -> void:
	_clear_call()


## Descarta el reporte pendiente por completo: cargas, posición e icono.
## Sin esto, un despacho fallido deja una llamada fantasma lista para
## completarse después con las coordenadas viejas de otro incidente.
func reset_pending_report() -> void:
	_call_state.reset_pending_report()
	_clear_call()


func icon() -> Label3D:
	if _icon != null and is_instance_valid(_icon):
		return _icon
	return null


## El jugador intimida al testigo: si es quien llama, se corta la llamada.
## Devuelve true si de verdad se canceló algo.
func intimidate(ped) -> bool:
	if _caller == null or ped != _caller:
		return false
	cancel()
	return true


# --- Señales globales ------------------------------------------------------

func _on_civilian_killed(killer) -> void:
	var player = _find_player()
	# Solo delata al jugador: una muerte entre peatones no es un crimen suyo.
	if player == null or killer != player:
		return
	var counted: bool = WantedManager.civilian_killed_already_counted(player.global_position)
	report_crime(player.global_position, null, "civilian_killed", counted)


func _on_vehicle_destroyed(vehicle) -> void:
	if not is_instance_valid(vehicle) or not (vehicle is Node3D):
		return
	# Solo denuncia la chatarra que provocó el jugador: un accidente de
	# tráfico, un coche de la IA o una patrulla no son su crimen.
	if not bool(vehicle.get_meta("player_caused", false)):
		return
	report_crime(vehicle.global_position, null, "vehicle_destroyed")


func _on_ped_down(ped, _pos: Vector3) -> void:
	if _caller != null and ped == _caller:
		cancel()


## Ruido de un disparo del jugador oído por una patrulla u oficial cercano.
func _on_player_noise(position: Vector3, radius: float, delta_threat: float) -> void:
	if GlobalSignals.is_player_dead or not _police_hears(position, radius):
		return
	WantedManager.apply_noise(position, delta_threat)


# --- Interno ---------------------------------------------------------------

func _start_call(caller) -> Node:
	var witness = _resolve_witness(_call_position, caller)
	if witness == null or _police_near(_call_position):
		reset_pending_report()
		return null
	_caller = witness
	_call_timer = CALL_TIME
	if _icon != null:
		_remove_icon()
	_icon = _build_icon(witness)
	GlobalSignals.emit_witness_call_started(witness, _call_position)
	return witness


func _complete_call() -> void:
	var witness = _caller
	var position := _call_position
	var load := ThreatRules.group(_loads)
	_clear_call()
	var next := mini(WantedManager.get_stars() + 1, ThreatRules.MAX_STARS)
	WantedManager.apply_witness_load(position, load, ThreatRules.center_for(next))
	_cooldown = COOLDOWN
	GlobalSignals.emit_witness_call_completed(witness)


func _clear_call() -> void:
	_caller = null
	_call_timer = 0.0
	_call_position = Vector3.ZERO
	_loads.clear()
	_call_signature = ""
	_remove_icon()


func _resolve_witness(position: Vector3, caller):
	# Un testigo explícito manda, pero también debe estar lo bastante cerca.
	if caller != null:
		if _is_available_witness(caller) \
				and caller.global_position.distance_to(position) <= MAX_DISTANCE:
			return caller
		return null

	var best = null
	var best_distance := MAX_DISTANCE
	for ped in AiScheduler.query_nodes(position, MAX_DISTANCE + 4.0, &"pedestrians"):
		if not _is_available_witness(ped):
			continue
		var distance: float = ped.global_position.distance_to(position)
		if distance < best_distance:
			best_distance = distance
			best = ped
	return best


func _is_available_witness(ped) -> bool:
	if ped == null or not is_instance_valid(ped):
		return false
	if not (ped is Node3D) or not ped.is_inside_tree():
		return false
	var state := ""
	if ped.has_method("get_state"):
		state = ped.get_state()
	if state == "dead" or state == "downed":
		return false
	if ped.has_method("is_downed") and ped.is_downed():
		return false
	return true


func _witness_valid(ped) -> bool:
	if not _is_available_witness(ped):
		return false
	return ped.global_position.distance_to(_call_position) <= CANCEL_DISTANCE


## Un policía cercano solo silencia al testigo si de verdad ve el delito.
func _police_near(position: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	for group_name in POLICE_GROUPS:
		for officer in AiScheduler.query_nodes(position, POLICE_CLEAR_RADIUS + 8.0, group_name):
			if not is_instance_valid(officer) or not (officer is Node3D):
				continue
			if officer.global_position.distance_to(position) > POLICE_CLEAR_RADIUS:
				continue
			if _officer_sees(officer, position, space):
				return true
	return false


func _officer_sees(officer: Node3D, position: Vector3,
		space: PhysicsDirectSpaceState3D) -> bool:
	var from := officer.global_position + Vector3.UP * 1.2
	var to: Vector3 = position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to, LOS_MASK)
	if officer is CollisionObject3D:
		query.exclude = [officer.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty() or to.distance_to(hit["position"]) < 1.2


## Nivel acústico con oclusión de muros (scripts/ai/acoustic_occlusion.gd).
func _police_hears(position: Vector3, radius: float) -> bool:
	return AcousticOcclusion.police_hears(self, position, radius, POLICE_GROUPS)


func _build_icon(witness) -> Label3D:
	var label := Label3D.new()
	label.name = "Call911"
	label.text = "911"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = ICON_COLOR
	label.font_size = 48
	# 48 px × 0.011 = unas 0.5 unidades de alto sobre la cabeza.
	label.pixel_size = 0.011
	label.outline_size = 10
	label.outline_modulate = Color(0.15, 0.02, 0.0, 1.0)
	label.position = ICON_OFFSET
	witness.add_child(label)
	return label


func _remove_icon() -> void:
	if _icon == null:
		return
	if is_instance_valid(_icon):
		if _icon.get_parent() != null:
			_icon.get_parent().remove_child(_icon)
		_icon.free()
	_icon = null


func _find_player():
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")
