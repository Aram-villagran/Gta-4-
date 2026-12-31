extends Node
## Arquetipo del peatón: civil, curioso que graba con el teléfono (gawker),
## pandillero armado (gang) o camorrista (brawler), encima de la IA base.

const VALID_ROLES := ["civil", "gawker", "gang", "brawler"]
const GAWK_RADIUS := 25.0
const HOSTILE_RADIUS := 10.0
const GAWK_DURATION := 5.0
const PHONE_OFFSET := Vector3(0.25, 1.25, -0.25)
const GANG_RANGE := 25.0
const GANG_COOLDOWN := 1.2
const GANG_DAMAGE := 6.0
const BRAWL_RANGE := 1.9
const BRAWL_COOLDOWN := 1.2
const BRAWL_DAMAGE := 7.0
const CHASE_INTERVAL := 0.5
const CHASE_SPEED := 4.2

var role := "civil"
var _role_locked := false
var _hostile := false
var _gawking := false
var _gawk_timer := 0.0
var _gawk_origin := Vector3.ZERO
var _attack_timer := 0.0
var _chase_timer := 0.0
var _player_ref = null
var _phone: MeshInstance3D = null
var _phone_light: OmniLight3D = null


func _ready() -> void:
	# 65 % civil, 20 % curioso, 15 % pandillero si nadie fijó el rol antes.
	if not _role_locked:
		var roll := randf()
		role = "civil" if roll < 0.65 else ("gawker" if roll < 0.85 else "gang")
	_build_phone()
	set_process(_gawking or _hostile)
	if not GlobalSignals.shots_fired.is_connected(_on_shots_fired):
		GlobalSignals.shots_fired.connect(_on_shots_fired)
	if not GlobalSignals.vehicle_damaged.is_connected(_on_vehicle_damaged):
		GlobalSignals.vehicle_damaged.connect(_on_vehicle_damaged)


func _process(delta: float) -> void:
	var parent = get_parent()
	if _incapacitated(parent):
		_gawking = false
		_set_phone_visible(false)
		return
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_chase_timer = maxf(_chase_timer - delta, 0.0)
	if _gawking:
		_update_gawking(parent, delta)
	elif _hostile and role == "gang":
		_update_gang(parent)
	elif _hostile and role == "brawler":
		_update_brawler(parent)


func set_role(role_name: String) -> void:
	if not VALID_ROLES.has(role_name):
		return
	role = role_name
	_role_locked = true
	_hostile = false
	if _gawking:
		_end_gawking(false)


func get_role() -> String: return role
func is_hostile() -> bool: return _hostile and (role == "gang" or role == "brawler")
func is_armed() -> bool: return role == "gang" and _hostile
func phone_visible() -> bool: return _phone != null and _phone.visible


func become_hostile() -> void:
	if _hostile:
		return
	if _gawking:
		_end_gawking(false)
	if role == "civil" or role == "gawker":
		role = "brawler"
	_hostile = true
	set_process(true)
	_attack_timer = 0.0
	_chase_timer = 0.0


## El peatón se detiene a grabar el origen del suceso durante 5 segundos.
func start_gawking(origin: Vector3) -> void:
	if _hostile or role == "gang" or role == "brawler":
		return
	var parent = get_parent()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _incapacitated(parent):
		return
	if _phone == null:
		_build_phone()
	_gawking = true
	set_process(true)
	_gawk_timer = GAWK_DURATION
	_gawk_origin = origin
	_set_phone_visible(true)
	_stop_walking(parent)
	_sync_phone(parent)
	_face_point(parent, origin)


## Ejecuta de inmediato el ataque del arquetipo sin esperar al temporizador.
## Devuelve true si el golpe o el disparo alcanzó al jugador.
func attack_once() -> bool:
	var parent = get_parent()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return false
	if _incapacitated(parent):
		return false
	var player = _get_player()
	if player == null:
		return false
	var dist: float = parent.global_position.distance_to(player.global_position)
	if role == "gang" and dist <= GANG_RANGE:
		_attack_timer = GANG_COOLDOWN
		return _fire_at_player(parent, player)
	if role == "brawler" and dist <= BRAWL_RANGE:
		_attack_timer = BRAWL_COOLDOWN
		return _punch_player(parent, player)
	return false


func _update_gawking(parent, delta: float) -> void:
	_gawk_timer -= delta
	if _gawk_timer <= 0.0:
		_end_gawking(true)
		return
	_stop_walking(parent)
	_face_point(parent, _gawk_origin)
	_sync_phone(parent)


func _update_gang(parent) -> void:
	var player = _get_player()
	if player == null:
		return
	_stop_walking(parent)
	_face_point(parent, player.global_position)
	if parent.global_position.distance_to(player.global_position) > GANG_RANGE:
		return
	if _attack_timer <= 0.0:
		_attack_timer = GANG_COOLDOWN
		_fire_at_player(parent, player)


func _update_brawler(parent) -> void:
	var player = _get_player()
	if player == null:
		return
	if _chase_timer <= 0.0:
		_chase_timer = CHASE_INTERVAL
		if "_target_pos" in parent:
			parent._target_pos = player.global_position
	var to_player: Vector3 = player.global_position - parent.global_position
	to_player.y = 0.0
	if to_player.length() <= BRAWL_RANGE:
		_stop_walking(parent)
		_face_point(parent, player.global_position)
		if _attack_timer <= 0.0:
			_attack_timer = BRAWL_COOLDOWN
			_punch_player(parent, player)
		return
	# Persigue más rápido que un civil mientras se acerca.
	if parent is CharacterBody3D:
		parent.velocity.x = to_player.normalized().x * CHASE_SPEED
		parent.velocity.z = to_player.normalized().z * CHASE_SPEED


func _end_gawking(repick: bool) -> void:
	_gawking = false
	set_process(_hostile)
	_gawk_timer = 0.0
	_set_phone_visible(false)
	var parent = get_parent()
	if repick and is_instance_valid(parent) and parent.has_method("_pick_new_target"):
		parent._pick_new_target()


func _fire_at_player(parent, player) -> bool:
	var from: Vector3 = parent.global_position + Vector3(0.0, 1.2, 0.0)
	var to: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	GlobalSignals.emit_shot(from, 0)
	if not player.has_method("take_damage"):
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var result = parent.get_world_3d().direct_space_state.intersect_ray(query)
	if not result.is_empty() and result.collider != player:
		return false
	preload("res://scripts/combat/player_cover.gd").shoot(player, GANG_DAMAGE, (to - from).normalized(), from)
	return true


func _punch_player(parent, player) -> bool:
	var to_player: Vector3 = player.global_position - parent.global_position
	to_player.y = 0.0
	if to_player.length() > BRAWL_RANGE or not player.has_method("take_damage"):
		return false
	player.take_damage(BRAWL_DAMAGE, to_player.normalized() * 5.0 + Vector3.UP, false)
	return true


func _on_shots_fired(position: Vector3, _weapon_type: int) -> void: _react_to_event(position)


func _on_vehicle_damaged(vehicle, _damage: float) -> void:
	if is_instance_valid(vehicle): _react_to_event(vehicle.global_position)


func _react_to_event(origin: Vector3) -> void:
	var parent = get_parent()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _incapacitated(parent):
		return
	var dist: float = parent.global_position.distance_to(origin)
	if role == "gawker" and not _hostile and dist <= GAWK_RADIUS:
		start_gawking(origin)
	elif (role == "gang" or role == "brawler") and dist <= HOSTILE_RADIUS:
		become_hostile()


func _build_phone() -> void:
	if _phone != null:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.09, 0.16, 0.02)
	var material := StandardMaterial3D.new()
	material.emission_enabled = true
	material.emission = Color(0.2, 0.6, 1.0, 1.0)
	material.emission_energy_multiplier = 2.0
	box.material = material
	_phone = MeshInstance3D.new()
	_phone.name = "Phone"
	_phone.mesh = box
	# Cuelga de este Node (no Node3D): se posiciona en coordenadas globales.
	_phone.top_level = true
	_phone.visible = false
	add_child(_phone)
	_phone_light = OmniLight3D.new()
	_phone_light.name = "PhoneLight"
	_phone_light.light_color = Color(0.35, 0.65, 1.0, 1.0)
	_phone_light.light_energy = 0.8
	_phone_light.omni_range = 2.5
	_phone_light.top_level = true
	_phone_light.visible = false
	add_child(_phone_light)


func _set_phone_visible(value: bool) -> void:
	if _phone != null: _phone.visible = value
	if _phone_light != null: _phone_light.visible = value


func _sync_phone(parent) -> void:
	if _phone == null:
		return
	var hand: Vector3 = parent.to_global(PHONE_OFFSET)
	_phone.global_position = hand
	_phone.rotation = Vector3(0.0, parent.rotation.y, 0.0)
	if _phone_light != null: _phone_light.global_position = hand


func _get_player():
	if is_instance_valid(_player_ref):
		return _player_ref
	if not is_inside_tree():
		return null
	_player_ref = get_tree().get_first_node_in_group("player")
	return _player_ref


func _incapacitated(parent) -> bool:
	var state: String = parent.get_state() if parent.has_method("get_state") else ""
	if state == "dead" or state == "downed":
		return true
	return parent.has_method("is_downed") and parent.is_downed()


func _stop_walking(parent) -> void:
	if "_target_pos" in parent:
		parent._target_pos = parent.global_position
	if parent is CharacterBody3D:
		parent.velocity.x = 0.0
		parent.velocity.z = 0.0


func _face_point(parent, point: Vector3) -> void:
	var to_point: Vector3 = point - parent.global_position
	to_point.y = 0.0
	if to_point.length() < 0.05: return
	parent.rotation.y = atan2(-to_point.x, -to_point.z)
