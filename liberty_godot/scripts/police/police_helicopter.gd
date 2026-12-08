extends CharacterBody3D
## Helicóptero policial: sobrevuela al jugador, lo ilumina con el foco de
## búsqueda y dispara ráfagas desde el aire. El nombre del nodo lo decide
## quien lo instancia. Grupos: "police" y "police_air".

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
	_build_hull()
	_build_rotors()
	_build_lights()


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


func _build_hull() -> void:
	var hull := _material(HULL_COLOR, 0.6, 0.35)
	var trim := _material(TRIM_COLOR, 0.4, 0.45)
	var glass := _material(GLASS_COLOR, 0.35, 0.12)
	var metal := _material(METAL_COLOR, 0.7, 0.4)

	_add_box(Vector3(2.2, 1.4, 5.0), Vector3.ZERO, hull, "Fuselage")
	var nose := SphereMesh.new()
	nose.radius = 0.95
	nose.height = 1.5
	nose.radial_segments = 16
	nose.rings = 8
	nose.material = hull
	var nose_instance := MeshInstance3D.new()
	nose_instance.name = "Nose"
	nose_instance.mesh = nose
	nose_instance.position = Vector3(0.0, 0.0, -2.4)
	add_child(nose_instance)
	_add_box(Vector3(1.8, 0.8, 1.4), Vector3(0.0, 0.35, -1.8), glass, "Canopy")
	_add_box(Vector3(1.7, 0.16, 5.2), Vector3(0.0, -0.55, 0.0), trim, "Stripe")
	_add_box(Vector3(0.45, 0.45, 4.2), Vector3(0.0, 0.25, 3.8), hull, "TailBoom")
	_add_box(Vector3(0.16, 1.2, 0.8), Vector3(0.0, 0.85, 5.8), trim, "TailFin")
	_add_box(Vector3(1.9, 0.1, 0.6), Vector3(0.0, 0.35, 4.5), metal, "Stabilizer")
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		_add_box(Vector3(0.12, 0.12, 3.2), Vector3(0.95 * side, -1.15, 0.2), metal,
			"Skid" + suffix)
		_add_box(Vector3(0.1, 0.75, 0.1), Vector3(0.85 * side, -0.75, -1.0), metal,
			"StrutFront" + suffix)
		_add_box(Vector3(0.1, 0.75, 0.1), Vector3(0.85 * side, -0.75, 1.2), metal,
			"StrutRear" + suffix)


func _build_rotors() -> void:
	var metal := _material(METAL_COLOR, 0.7, 0.4)
	_add_cylinder(0.16, 0.9, Vector3(0.0, 0.85, 0.0), metal, "Mast")

	_rotor = MeshInstance3D.new()
	_rotor.name = "Rotor"
	var hub := CylinderMesh.new()
	hub.top_radius = 0.7
	hub.bottom_radius = 0.7
	hub.height = 0.1
	hub.radial_segments = 20
	hub.material = metal
	_rotor.mesh = hub
	_rotor.position = Vector3(0.0, 1.3, 0.0)
	add_child(_rotor)
	for angle in [0.0, PI * 0.5]:
		var blade := BoxMesh.new()
		blade.size = Vector3(11.0, 0.06, 0.36)
		blade.material = metal
		var blade_instance := MeshInstance3D.new()
		blade_instance.mesh = blade
		blade_instance.rotation.y = angle
		_rotor.add_child(blade_instance)

	_tail_rotor = MeshInstance3D.new()
	_tail_rotor.name = "TailRotor"
	var tail_disc := CylinderMesh.new()
	tail_disc.top_radius = 0.55
	tail_disc.bottom_radius = 0.55
	tail_disc.height = 0.06
	tail_disc.radial_segments = 16
	tail_disc.material = metal
	_tail_rotor.mesh = tail_disc
	_tail_rotor.position = Vector3(0.3, 0.85, 5.85)
	_tail_rotor.rotation = Vector3(0.0, 0.0, PI * 0.5)
	add_child(_tail_rotor)


func _build_lights() -> void:
	_strobe_red = _make_strobe(Color(1.0, 0.12, 0.08, 1.0), Vector3(-0.95, -0.35, 2.1))
	_strobe_red.name = "StrobeRed"
	_strobe_blue = _make_strobe(Color(0.18, 0.38, 1.0, 1.0), Vector3(0.95, -0.35, 2.1))
	_strobe_blue.name = "StrobeBlue"

	_searchlight = SpotLight3D.new()
	_searchlight.name = "Searchlight"
	_searchlight.position = Vector3(0.0, -0.8, -1.5)
	_searchlight.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_searchlight.light_color = Color(1.0, 0.97, 0.85, 1.0)
	_searchlight.light_energy = SEARCHLIGHT_ENERGY
	_searchlight.spot_range = SEARCHLIGHT_RANGE
	_searchlight.spot_angle = 18.0
	_searchlight.shadow_enabled = false
	add_child(_searchlight)


func _make_strobe(color: Color, offset: Vector3) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = STROBE_ENERGY
	light.omni_range = STROBE_RANGE
	light.shadow_enabled = false
	light.position = offset
	add_child(light)

	var material := _material(color, 0.2, 0.3)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.22, 0.16, 0.22)
	mesh.material = material
	var bulb := MeshInstance3D.new()
	bulb.mesh = mesh
	light.add_child(bulb)
	return light


func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _add_box(size: Vector3, offset: Vector3, material: Material,
		node_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)
	return instance


func _add_cylinder(radius: float, height: float, offset: Vector3, material: Material,
		node_name: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)
	return instance
