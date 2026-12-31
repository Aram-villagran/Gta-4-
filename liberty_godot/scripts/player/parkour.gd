extends Node3D
## Parkour del jugador: escaleras de incendio procedurales, trepar bardas bajas
## y deslizarse sobre el cofre de un coche en marcha. Se cuelga como hijo
## "Parkour" del CharacterBody3D del jugador y solo toca su velocity cuando
## actúa (trepar, subir por la escalera o deslizarse), nunca la gravedad.

const WORLD_LAYER := 1; const VEHICLE_LAYER := 2; const SIDEWALK_Y := 0.18
const ROOF_TOP_Y := 12.0; const ROOF_STAND_Y := 12.6
const LADDER_TOP_LOCAL := ROOF_TOP_Y - SIDEWALK_Y; const LADDER_SPEED := 4.5
const LADDER_RADIUS := 1.0; const BOARD_RADIUS := 2.5; const LADDER_GAP := 1.6
const LANDING_WIDTH := 0.8; const LANDING_DEPTH := 1.2; const RUNG_SPACING := 0.35
const LANDING_HEIGHTS: Array[float] = [2.82, 5.82, 8.82, 11.82]
const CHEST_HEIGHT := 1.0; const KNEE_HEIGHT := 0.5; const CLIMB_REACH := 1.2
const CLIMB_MIN_HEIGHT := 0.35; const CLIMB_MAX_HEIGHT := 1.75
const CLIMB_SPEED := 6.2; const CLIMB_IMPULSE := 0.9; const CLIMB_DURATION := 0.5
const AUTO_CLIMB_INTERVAL := 0.2; const SLIDE_REACH := 1.1
const SLIDE_MIN_SPEED := 4.0; const SLIDE_FORWARD := 3.5; const SLIDE_UP := 2.2
const SLIDE_DURATION := 0.6; const LADDER_VIEW := 150.0

var _player: CharacterBody3D = null; var _metal: StandardMaterial3D = null
var _ladders: Array = []; var _ladder_nodes: Array = []; var _climb_height := 0.0
var _climb_normal := Vector3.ZERO; var _auto_timer := 0.0
var _climb_timer := 0.0; var _slide_timer := 0.0
var _climbing := false; var _sliding := false; var _frame := SurfaceTool.new()
var _slide_vehicle = null; var _ladder_index := -1
var _ray_query := PhysicsRayQueryParameters3D.new()  # reutilizada en cada rayo

func _ready() -> void:
	add_to_group("parkour")
	_player = get_parent() as CharacterBody3D
	if _player != null: _ray_query.exclude = [_player.get_rid()]
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.075, 0.082, 0.09)
	_metal.metallic = 0.72; _metal.roughness = 0.46
	# Cara sur del edificio de la manzana (25, 0) y cara oeste del de (-25, 0).
	_build_ladder(0, Vector3(30.0, SIDEWALK_Y, 18.2), Vector3(0.0, 0.0, 1.0),
		Vector3(30.0, ROOF_STAND_Y, 17.2))
	_build_ladder(1, Vector3(-43.2, SIDEWALK_Y, 0.0), Vector3(-1.0, 0.0, 0.0),
		Vector3(-42.2, ROOF_STAND_Y, 0.0))

func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_tick_timers(delta)
	if GlobalSignals.is_player_dead:
		_climbing = false; _sliding = false; _ladder_index = -1
		return
	var on_floor := _player.is_on_floor()
	if on_floor: _climbing = false
	_try_ladder()
	if _climbing and not on_floor:
		_keep_on_wall()
	_try_auto_climb()

func _tick_timers(delta: float) -> void:
	_climb_timer = maxf(_climb_timer - delta, 0.0)
	_auto_timer = maxf(_auto_timer - delta, 0.0)
	_slide_timer = maxf(_slide_timer - delta, 0.0)
	if _climb_timer <= 0.0:
		_climbing = false
	if _slide_timer <= 0.0:
		_sliding = false

## Intento automático: pared delante, W pulsada y en suelo, cada 0.2 s.
func _try_auto_climb() -> void:
	if _ladder_index >= 0 or _climbing or _auto_timer > 0.0:
		return
	if not _player.is_on_floor() or not _w_pressed():
		return
	_auto_timer = AUTO_CLIMB_INTERVAL
	try_climb()

## Sube por la escalera más cercana si se está a menos de 1 m de su base.
func _try_ladder() -> void:
	var pos := _player.global_position
	var index := _nearest_ladder(pos, LADDER_RADIUS)
	if index < 0 or not _w_pressed() or pos.y >= ROOF_STAND_Y - 0.15:
		_ladder_index = -1; return
	_ladder_index = index
	if pos.y >= ROOF_TOP_Y:
		_player.global_position = roof_position(index)
		_player.velocity = Vector3.ZERO
		_ladder_index = -1
		return
	var base := ladder_base(index)
	var velocity := _player.velocity
	velocity.y = LADDER_SPEED
	# Centrado firme en el carril: la escalera pasa por el hueco de los rellanos.
	var axis := Vector3(base.x - pos.x, 0.0, base.z - pos.z)
	if axis.length() > 0.05:
		var pull := axis.normalized() * minf(axis.length() * 5.0, 3.0)
		velocity.x = pull.x
		velocity.z = pull.z
	else: velocity.x = 0.0; velocity.z = 0.0
	_player.velocity = velocity

## Mantiene al jugador pegado al muro durante el impulso de escalada.
func _keep_on_wall() -> void:
	if _climb_normal.length_squared() < 0.01:
		return
	var velocity := _player.velocity; var outward := velocity.dot(_climb_normal)
	if outward > 0.0:
		velocity -= _climb_normal * outward
	_player.velocity = velocity

## Trepa una barda o muro bajo: salto vertical y empuje suave hacia el muro.
func try_climb() -> bool:
	if not _can_act() or _climb_timer > 0.0:
		return false
	var forward := _forward()
	var origin := _player.global_position + Vector3.UP * CHEST_HEIGHT
	var hit := _cast_ray(origin, forward, CLIMB_REACH, WORLD_LAYER)
	if hit.is_empty():
		return false
	var hit_position: Vector3 = hit["position"]
	var height := hit_position.y - _player.global_position.y
	if height < CLIMB_MIN_HEIGHT or height > CLIMB_MAX_HEIGHT:
		return false
	var normal: Vector3 = hit["normal"]; normal.y = 0.0
	normal = -forward if normal.length_squared() < 0.01 else normal.normalized()
	var velocity := _player.velocity; velocity.y = CLIMB_SPEED
	velocity -= normal * CLIMB_IMPULSE
	_player.velocity = velocity
	_climb_normal = normal; _climb_height = height; _climbing = true
	_climb_timer = CLIMB_DURATION; _auto_timer = AUTO_CLIMB_INTERVAL
	return true

## Deslizamiento sobre el cofre de un vehículo en movimiento.
func try_slide() -> bool:
	if not _can_act():
		return false
	var forward := _forward()
	var origin := _player.global_position + Vector3.UP * KNEE_HEIGHT
	var hit := _cast_ray(origin, forward, SLIDE_REACH, WORLD_LAYER | VEHICLE_LAYER)
	if hit.is_empty():
		return false
	var collider = hit["collider"]
	if collider == null or not collider.is_in_group("vehicles"):
		return false
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if speed < SLIDE_MIN_SPEED: return false
	_player.velocity += forward * SLIDE_FORWARD + Vector3.UP * SLIDE_UP
	_sliding = true; _slide_timer = SLIDE_DURATION; _slide_vehicle = collider
	return true

## Subida directa de prueba: teletransporta a la azotea de la escalera más cercana.
func climb_fire_escape(player) -> bool:
	if player == null or GlobalSignals.is_player_dead:
		return false
	var index := _nearest_ladder(player.global_position, BOARD_RADIUS)
	if index < 0: return false
	player.global_position = roof_position(index)
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	_ladder_index = -1
	return true

func is_climbing() -> bool: return _climbing and _climb_timer > 0.0
func last_climb_height() -> float: return _climb_height
func climb_cooldown() -> float: return maxf(_climb_timer, _auto_timer)
func last_slide_vehicle(): return _slide_vehicle
func ladders() -> Array: return _ladder_nodes.duplicate()

func roof_position(index: int = 0) -> Vector3:
	if _ladders.is_empty():
		return Vector3(0.0, ROOF_STAND_Y, 0.0)
	return _ladders[clampi(index, 0, _ladders.size() - 1)]["roof"]

func ladder_base(index: int = 0) -> Vector3:
	if _ladders.is_empty():
		return Vector3(0.0, SIDEWALK_Y, 0.0)
	return _ladders[clampi(index, 0, _ladders.size() - 1)]["base"]

## Verdadero si el jugador está sobre la azotea de cualquiera de los dos edificios.
func is_on_roof(player) -> bool:
	var body = _player if player == null else player
	if body == null or body.global_position.y < 11.5:
		return false
	var pos: Vector3 = body.global_position
	var near_a := absf(pos.x - 25.0) <= 18.0 and absf(pos.z) <= 18.0
	var near_b := absf(pos.x + 25.0) <= 18.0 and absf(pos.z) <= 18.0
	return near_a or near_b

func _can_act() -> bool:
	return _player != null and is_instance_valid(_player) \
		and not GlobalSignals.is_player_dead and not GlobalSignals.ui_blocking

func _w_pressed() -> bool:
	return not GlobalSignals.ui_blocking and Input.is_physical_key_pressed(KEY_W)

func _forward() -> Vector3:
	var forward := -_player.global_transform.basis.z
	forward.y = 0.0
	return Vector3.FORWARD if forward.length_squared() < 0.0001 else forward.normalized()

func _cast_ray(origin: Vector3, direction: Vector3, distance: float, mask: int) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {}
	_ray_query.from = origin
	_ray_query.to = origin + direction * distance
	_ray_query.collision_mask = mask
	return world.direct_space_state.intersect_ray(_ray_query)

func _nearest_ladder(pos: Vector3, radius: float) -> int:
	var best := -1; var best_distance := radius
	for i in _ladders.size():
		var base: Vector3 = _ladders[i]["base"]
		var distance := Vector2(pos.x - base.x, pos.z - base.z).length()
		if distance <= best_distance:
			best_distance = distance; best = i
	return best

## --- Construcción procedural de una escalera de incendio metálica ---

func _build_ladder(index: int, base: Vector3, outward: Vector3,
		roof: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "FireEscape_%d" % index
	body.collision_layer = WORLD_LAYER
	# Vive en el escenario, no bajo el jugador: una escalera es estática.
	var host := get_tree().current_scene as Node3D
	if host == null: host = self
	host.add_child(body)
	body.global_position = base
	var width_axis := outward.cross(Vector3.UP).normalized()
	_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_add_box(body, Vector3(0.07, LADDER_TOP_LOCAL, 0.07),
			width_axis * side * 0.72 + Vector3.UP * LADDER_TOP_LOCAL * 0.5)
	_build_rungs(body, width_axis)
	for level in LANDING_HEIGHTS:
		_build_landing(body, width_axis, outward, level)
	var frame := MeshInstance3D.new()
	frame.name = "Frame"; frame.mesh = _frame.commit()
	frame.material_override = _metal; frame.visibility_range_end = LADDER_VIEW; body.add_child(frame)
	_ladders.append({"index": index, "base": base, "roof": roof,
		"outward": outward, "node": body}); _ladder_nodes.append(body)

func _build_rungs(parent: Node3D, width_axis: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = _oriented_size(width_axis, LADDER_GAP - 0.18, 0.06, 0.06)
	var rungs := MultiMesh.new()
	rungs.transform_format = MultiMesh.TRANSFORM_3D
	rungs.mesh = mesh
	rungs.instance_count = int((LADDER_TOP_LOCAL - 0.5) / RUNG_SPACING) + 1
	for i in rungs.instance_count:
		rungs.set_instance_transform(i,
			Transform3D(Basis(), Vector3.UP * (0.5 + float(i) * RUNG_SPACING)))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Rungs"; instance.multimesh = rungs
	instance.visibility_range_end = LADDER_VIEW
	instance.material_override = _metal; parent.add_child(instance)

## Rellano partido en dos bandejas para dejar libre el carril de la escalera.
func _build_landing(parent: Node3D, width_axis: Vector3, outward: Vector3,
		level: float) -> void:
	var size := _oriented_size(width_axis, LANDING_WIDTH, 0.12, LANDING_DEPTH)
	var offset := LADDER_GAP * 0.5 + LANDING_WIDTH * 0.5
	for side in [-1.0, 1.0]:
		var center: Vector3 = outward * (LANDING_DEPTH * 0.5 + 0.05) \
			+ width_axis * side * offset + Vector3.UP * (level - 0.06)
		_add_box(parent, size, center, true)
		_build_railing(parent, width_axis, outward, level, side)

func _build_railing(parent: Node3D, width_axis: Vector3, outward: Vector3,
		level: float, side: float) -> void:
	var rail_y := level + 1.0; var middle := LADDER_GAP * 0.5 + LANDING_WIDTH * 0.5
	var inner := LADDER_GAP * 0.5 + 0.02
	var outer := LADDER_GAP * 0.5 + LANDING_WIDTH - 0.02
	for edge in [inner, outer]:
		_add_box(parent, Vector3(0.06, 1.0, 0.06),
			outward * (LANDING_DEPTH + 0.05) + width_axis * side * edge
			+ Vector3.UP * (level + 0.5))
	_add_box(parent, _oriented_size(width_axis, LANDING_WIDTH, 0.06, 0.06),
		outward * (LANDING_DEPTH + 0.05) + width_axis * side * middle
		+ Vector3.UP * rail_y)
	_add_box(parent, _oriented_size(width_axis, 0.06, 0.06, LANDING_DEPTH),
		outward * (LANDING_DEPTH * 0.5 + 0.05) + width_axis * side * outer
		+ Vector3.UP * rail_y)

## Suma una caja a la malla única de la escalera y, si se pide, su colisionador.
func _add_box(parent: Node3D, size: Vector3,
		position3: Vector3, collide := false) -> void:
	var mesh := BoxMesh.new(); mesh.size = size
	_frame.append_from(mesh, 0, Transform3D(Basis(), position3))
	if not collide:
		return
	var collision := CollisionShape3D.new(); var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = position3
	parent.add_child(collision)

## Orienta una caja según el eje de ancho de la fachada (X o Z).
func _oriented_size(width_axis: Vector3, width: float, height: float,
		depth: float) -> Vector3:
	if absf(width_axis.x) > 0.5:
		return Vector3(width, height, depth)
	return Vector3(depth, height, width)
