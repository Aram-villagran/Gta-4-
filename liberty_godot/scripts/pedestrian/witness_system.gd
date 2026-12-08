extends Node3D
## Testigos de crimen: un peatón cercano llama al 911, muestra un icono "911"
## sobre la cabeza y, si nadie lo interrumpe, sube el nivel de búsqueda.
## Intimidarlo o derribarlo cancela la llamada.

const CALL_TIME := 4.0
const MAX_DISTANCE := 25.0
const CANCEL_DISTANCE := 45.0
const COOLDOWN := 10.0
const POLICE_CLEAR_RADIUS := 60.0

const POLICE_GROUPS := ["police", "police_officers"]
const ICON_OFFSET := Vector3(0.0, 2.2, 0.0)
const ICON_COLOR := Color(1.0, 0.45, 0.1, 1.0)

var _caller = null
var _icon: Label3D = null
var _call_position := Vector3.ZERO
var _call_timer := 0.0
var _cooldown := 0.0


func _ready() -> void:
	if not GlobalSignals.civilian_killed.is_connected(_on_civilian_killed):
		GlobalSignals.civilian_killed.connect(_on_civilian_killed)
	if not GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	if not GlobalSignals.pedestrian_down.is_connected(_on_ped_down):
		GlobalSignals.pedestrian_down.connect(_on_ped_down)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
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
func report_crime(position: Vector3, caller = null) -> Node:
	if is_calling() or _cooldown > 0.0 or GlobalSignals.is_player_dead:
		return null
	if not is_inside_tree():
		return null

	var witness = _resolve_witness(position, caller)
	if witness == null:
		return null
	if _police_near(witness.global_position):
		return null

	_caller = witness
	_call_position = position
	_call_timer = CALL_TIME
	if _icon != null:
		_remove_icon()
	_icon = _build_icon(witness)
	GlobalSignals.emit_witness_call_started(witness, witness.global_position)
	return witness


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
	report_crime(player.global_position)


func _on_vehicle_destroyed(vehicle) -> void:
	if not is_instance_valid(vehicle) or not (vehicle is Node3D):
		return
	# Solo denuncia la chatarra que provocó el jugador: un accidente de
	# tráfico, un coche de la IA o una patrulla no son su crimen.
	if not bool(vehicle.get_meta("player_caused", false)):
		return
	report_crime(vehicle.global_position)


func _on_ped_down(ped, _pos: Vector3) -> void:
	if _caller != null and ped == _caller:
		cancel()


# --- Interno ---------------------------------------------------------------

func _complete_call() -> void:
	var witness = _caller
	_clear_call()
	WantedManager.set_stars(WantedManager.get_stars() + 1)
	_cooldown = COOLDOWN
	GlobalSignals.emit_witness_call_completed(witness)


func _clear_call() -> void:
	_caller = null
	_call_timer = 0.0
	_call_position = Vector3.ZERO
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
	for ped in get_tree().get_nodes_in_group("pedestrians"):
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


func _police_near(position: Vector3) -> bool:
	if not is_inside_tree():
		return false
	for group_name in POLICE_GROUPS:
		for officer in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(officer) or not (officer is Node3D):
				continue
			if officer.global_position.distance_to(position) <= POLICE_CLEAR_RADIUS:
				return true
	return false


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
