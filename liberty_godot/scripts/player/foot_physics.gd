extends RefCounted
## Física de apoyo del peatón: conserva el sprint al saltar y aterrizar, y
## evita que el contacto con props rígidos ligeros catapulte o frene en seco.

const ACCELERATION := 12.0
const SWIM_SPEED := 3.5
const SWIM_SINK_SPEED := -0.8
const SWIM_IMPULSE := 3.0
const LAUNCH_CAP := 5.0
const PROP_MAX_MASS := 250.0
const PROP_GUARD_TIME := 0.15
const PUSH_RATE := 9.0
const PUSH_MAX_SPEED := 4.5
const LATERAL_PUSH_CAP := 4.5
const WALL_NORMAL_Y := 0.7
## Un cambio de posición mayor entre dos pasos es un teletransporte.
const TELEPORT_DISTANCE := 2.0
const FLOOR_LAYERS := 0xFFFFFFFF

var _sprinting_air := false
var _air_speed := 0.0
var _air_dir := Vector3.ZERO
var _was_on_floor := true
var _prop_guard := 0.0
var _intent := Vector3.ZERO
var _last_position := Vector3.INF
var _last_frame := -1
var _pre_move_y := 0.0
var _pre_horizontal := Vector3.ZERO


func reset() -> void:
	_sprinting_air = false
	_air_speed = 0.0
	_air_dir = Vector3.ZERO
	_was_on_floor = true
	_prop_guard = 0.0
	_intent = Vector3.ZERO
	_pre_move_y = 0.0
	_pre_horizontal = Vector3.ZERO


## Movimiento horizontal, salto asistido y conservación de inercia en el aire.
func step_horizontal(body: CharacterBody3D, delta: float, direction: Vector3,
		speed: float, swimming_now: bool, sprinting: bool) -> void:
	_forget_stale_floor(body)
	var on_floor := body.is_on_floor()
	if _prop_guard > 0.0:
		_prop_guard = maxf(_prop_guard - delta, 0.0)
		if body.velocity.y > LAUNCH_CAP:
			body.velocity.y = LAUNCH_CAP
	if swimming_now:
		_swim(body, delta, direction)
		_was_on_floor = on_floor
		return
	if on_floor:
		_step_ground(body, delta, direction, speed, sprinting)
	else:
		_step_air(body, delta, direction, speed, sprinting)
	_was_on_floor = on_floor
	_intent = Vector3(body.velocity.x, 0.0, body.velocity.z)


## Godot mide la velocidad del suelo anterior en la posición nueva: tras un
## teletransporte o una pausa, un coche que apenas gira lanza a 65 m/s desde 1 km.
func _forget_stale_floor(body: CharacterBody3D) -> void:
	var continuous := Engine.get_physics_frames() == _last_frame + 1 \
		and body.global_position.distance_to(_last_position) < TELEPORT_DISTANCE
	body.platform_floor_layers = FLOOR_LAYERS if continuous else 0


func _step_ground(body: CharacterBody3D, delta: float, direction: Vector3,
		speed: float, sprinting: bool) -> void:
	if not _was_on_floor:
		if sprinting and _sprinting_air:
			_preserve_landing(body, speed)
		elif not sprinting:
			_sprinting_air = false
	elif not sprinting:
		_sprinting_air = false
	_lerp_horizontal(body, direction * speed, delta)


func _step_air(body: CharacterBody3D, delta: float, direction: Vector3,
		speed: float, sprinting: bool) -> void:
	if _was_on_floor and body.velocity.y > 0.5 \
			and (sprinting or _flat_speed(body) > speed + 0.5):
		_air_speed = maxf(_flat_speed(body), speed)
		_air_dir = _flat_dir(body, direction)
		_sprinting_air = true
	if _sprinting_air:
		return
	_lerp_horizontal(body, direction * speed, delta)


func _lerp_horizontal(body: CharacterBody3D, target: Vector3, delta: float) -> void:
	var blend := 1.0 - exp(-ACCELERATION * delta)
	body.velocity.x = lerpf(body.velocity.x, target.x, blend)
	body.velocity.z = lerpf(body.velocity.z, target.z, blend)


func _preserve_landing(body: CharacterBody3D, speed: float) -> void:
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var keep := maxf(_air_speed, speed)
	if flat.length() < keep:
		var dir := flat.normalized() if flat.length_squared() > 0.01 else _air_dir
		if dir.length_squared() > 0.01:
			flat = dir * keep
	body.velocity.x = flat.x
	body.velocity.z = flat.z


func _swim(body: CharacterBody3D, delta: float, direction: Vector3) -> void:
	var target := direction * SWIM_SPEED
	var blend := 1.0 - exp(-ACCELERATION * delta)
	body.velocity.x = lerpf(body.velocity.x, target.x, blend)
	body.velocity.z = lerpf(body.velocity.z, target.z, blend)
	var flat := Vector2(body.velocity.x, body.velocity.z)
	if flat.length() > SWIM_SPEED:
		flat = flat.normalized() * SWIM_SPEED
		body.velocity.x = flat.x
		body.velocity.z = flat.y
	body.velocity.y = lerpf(body.velocity.y, SWIM_SINK_SPEED, 0.08)
	if Input.is_physical_key_pressed(KEY_SPACE):
		body.velocity.y = minf(body.velocity.y + SWIM_IMPULSE, SWIM_IMPULSE)


func _flat_speed(body: CharacterBody3D) -> float:
	return Vector2(body.velocity.x, body.velocity.z).length()


func _flat_dir(body: CharacterBody3D, direction: Vector3) -> Vector3:
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if flat.length_squared() > 0.01:
		return flat.normalized()
	if direction.length_squared() > 0.01:
		return direction.normalized()
	return Vector3.ZERO


## Guarda la velocidad previa a move_and_slide para medir empujes de colisión.
func before_move(body: CharacterBody3D) -> void:
	_pre_move_y = body.velocity.y
	_pre_horizontal = Vector3(body.velocity.x, 0.0, body.velocity.z)


## Tras move_and_slide: limita lanzamientos por props ligeros y empuja suave.
func post_move(body: CharacterBody3D, delta: float) -> void:
	_last_position = body.global_position
	_last_frame = Engine.get_physics_frames()
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		var collider = collision.get_collider()
		if collision.get_normal().y < WALL_NORMAL_Y and _is_lateral_solid(collider):
			_cap_lateral_bounce(body)
		if collider is RigidBody3D and (collider as RigidBody3D).mass <= PROP_MAX_MASS:
			_on_prop_contact(body, collider as RigidBody3D, collision, delta)


func _is_lateral_solid(collider: Variant) -> bool:
	if collider is StaticBody3D or collider is AnimatableBody3D:
		return true
	if collider is RigidBody3D:
		var rigid := collider as RigidBody3D
		if rigid.mass > PROP_MAX_MASS or rigid.is_in_group(&"vehicles"):
			return true
	return collider is Node and (collider as Node).is_in_group(&"vehicles")


func _cap_lateral_bounce(body: CharacterBody3D) -> void:
	if body.velocity.y > _pre_move_y:
		body.velocity.y = _pre_move_y
	var extra := Vector3(body.velocity.x - _pre_horizontal.x, 0.0, body.velocity.z - _pre_horizontal.z)
	if extra.length() > LATERAL_PUSH_CAP:
		extra = extra.normalized() * LATERAL_PUSH_CAP
	body.velocity.x = _pre_horizontal.x + extra.x
	body.velocity.z = _pre_horizontal.z + extra.z


func _on_prop_contact(body: CharacterBody3D, prop: RigidBody3D,
		collision: KinematicCollision3D, delta: float) -> void:
	_prop_guard = PROP_GUARD_TIME
	if body.velocity.y > LAUNCH_CAP:
		body.velocity.y = LAUNCH_CAP
	var normal := collision.get_normal()
	if _intent.length_squared() < 0.04 or _intent.dot(normal) > -0.1:
		return
	var target := _intent
	if target.length() > PUSH_MAX_SPEED:
		target = target.normalized() * PUSH_MAX_SPEED
	var prop_flat := Vector3(prop.linear_velocity.x, 0.0, prop.linear_velocity.z)
	var blend := clampf(PUSH_RATE * delta, 0.0, 1.0)
	var push := (target - prop_flat) * blend
	if push.dot(target) <= 0.0:
		return
	prop.apply_central_impulse(push * prop.mass)
