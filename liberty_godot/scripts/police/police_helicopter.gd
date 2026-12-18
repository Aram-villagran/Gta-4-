extends CharacterBody3D
## Helicóptero policial: sobrevuela al jugador, lo ilumina con el foco de
## búsqueda y dispara ráfagas desde el aire. El nombre del nodo lo decide
## quien lo instancia. Grupos: "police" y "police_air".

const PoliceHelicopterBuilder := preload("res://scripts/police/police_helicopter_builder.gd")

const ALTITUDE := 26.0
const BURST_COOLDOWN := 2.5
const BURST_DAMAGE := 7.0
const BURST_RANGE := 60.0
const HOVER_SPEED := 18.0

const MIN_ALTITUDE := 18.0
const ACCELERATION := 2.6
const TURN_RATE := 1.4
const ROTOR_SPIN := 22.0
const STROBE_INTERVAL := 0.16
const STROBE_ENERGY := 3.0
const STROBE_RANGE := 9.0
const SEARCHLIGHT_RANGE := 45.0
const SEARCHLIGHT_ENERGY := 6.0
const RAY_MASK := 1

const HULL_COLOR := Color(0.05, 0.09, 0.2, 1.0)
const TRIM_COLOR := Color(0.82, 0.84, 0.88, 1.0)
const GLASS_COLOR := Color(0.02, 0.05, 0.07, 1.0)
const METAL_COLOR := Color(0.12, 0.13, 0.15, 1.0)

var _rotor: MeshInstance3D = null
var _tail_rotor: MeshInstance3D = null
var _searchlight: SpotLight3D = null
var _strobe_red: OmniLight3D = null
var _strobe_blue: OmniLight3D = null
var _burst_timer := BURST_COOLDOWN
var _strobe_timer := 0.0
var _red_on := true


func _ready() -> void:
	add_to_group("police")
	add_to_group("police_air")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 0
	var parts := PoliceHelicopterBuilder.build(self, HULL_COLOR, TRIM_COLOR,
		GLASS_COLOR, METAL_COLOR, STROBE_ENERGY, STROBE_RANGE,
		SEARCHLIGHT_ENERGY, SEARCHLIGHT_RANGE)
	_rotor = parts["rotor"] as MeshInstance3D
	_tail_rotor = parts["tail_rotor"] as MeshInstance3D
	_strobe_red = parts["strobe_red"] as OmniLight3D
	_strobe_blue = parts["strobe_blue"] as OmniLight3D
	_searchlight = parts["searchlight"] as SpotLight3D


func _physics_process(delta: float) -> void:
	_rotor.rotate_y(ROTOR_SPIN * delta)
	_tail_rotor.rotate_object_local(Vector3.UP, ROTOR_SPIN * 1.8 * delta)
	_update_strobe(delta)

	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		velocity = Vector3.ZERO
		return

	var sees := _has_line_of_sight(player)
	if sees: WantedManager.saw(player.global_position, WantedManager.current_signature())
	var focus: Vector3 = player.global_position if sees else WantedManager.search_center()
	# Hover sobre la posición conocida sin gravedad y sin bajar de la altura mínima.
	var hover: Vector3 = focus + Vector3.UP * ALTITUDE
	var desired: Vector3 = (hover - global_position).limit_length(HOVER_SPEED)
	velocity = velocity.lerp(desired, clampf(ACCELERATION * delta, 0.0, 1.0))
	move_and_slide()
	global_position.y = maxf(global_position.y, MIN_ALTITUDE)
	_face_player(focus, delta)
	_aim_searchlight(focus)
	_burst_timer = maxf(_burst_timer - delta, 0.0)
	if _burst_timer > 0.0 or GlobalSignals.is_player_dead:
		return
	if not sees:
		return
	if distance_to_player() > BURST_RANGE:
		return
	if fire_burst():
		_burst_timer = BURST_COOLDOWN


## Ráfaga desde el aire: solo hace daño si el primer impacto es el jugador.
func fire_burst() -> bool:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player.has_method("take_damage"):
		return false
	# El origen del jugador está en el centro de su cápsula: se apunta al cuerpo.
	var query := PhysicsRayQueryParameters3D.create(global_position,
		player.global_position, RAY_MASK)
	query.exclude = [get_rid()]
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty() or result.get("collider") != player:
		return false
	player.take_damage(BURST_DAMAGE, Vector3.DOWN * 2.0, false)
	GlobalSignals.emit_shot(global_position, 1)
	return true


func has_searchlight() -> bool:
	return _searchlight != null and is_instance_valid(_searchlight) \
		and _searchlight.visible


func distance_to_player() -> float:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return INF
	return global_position.distance_to(player.global_position)


func target_altitude() -> float:
	return ALTITUDE


func _face_player(focus: Vector3, delta: float) -> void:
	var flat: Vector3 = focus - global_position
	flat.y = 0.0
	if flat.length_squared() < 0.04:
		return
	var target_yaw := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(TURN_RATE * delta, 0.0, 1.0))


func _aim_searchlight(point: Vector3) -> void:
	if _searchlight == null:
		return
	var focus: Vector3 = point + Vector3.UP * 1.0
	var flat := Vector2(focus.x - global_position.x, focus.z - global_position.z)
	if flat.length() < 0.2:
		# Justo encima del jugador: el foco apunta recto hacia abajo.
		_searchlight.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		return
	_searchlight.look_at(focus, Vector3.UP)


func _has_line_of_sight(player) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position,
		player.global_position + Vector3.UP * 1.0, RAY_MASK)
	query.exclude = [get_rid()]
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	# Sin impacto el aire está despejado; el foco apunta algo por encima del
	# jugador, así que solo un obstáculo real (coche, muro) bloquea el disparo.
	return result.is_empty() or result.get("collider") == player


func _update_strobe(delta: float) -> void:
	_strobe_timer += delta
	if _strobe_timer < STROBE_INTERVAL:
		return
	_strobe_timer = 0.0
	_red_on = not _red_on
	_strobe_red.visible = _red_on
	_strobe_blue.visible = not _red_on

