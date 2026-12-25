extends Node
## Cobertura táctica del jugador: con C junto a un muro o un coche parado se pega a él.
## Cubierto no recibe tiros de frente, asomado (apuntar o disparar) recibe una parte y
## por la espalda recibe el daño entero.

const Solver := preload("res://scripts/combat/cover_spot_solver.gd")
const Controller := preload("res://scripts/combat/tactical_cover_controller.gd")
const Resolver := preload("res://scripts/combat/cover_fire_resolver.gd")

const REACH := 1.3
const LEAVE_DISTANCE := 1.4
## Alturas desde el centro de la cápsula (0,9 m): 0,7 y 1,4 m sobre el suelo.
const LOW_RAY := -0.20
const HIGH_RAY := 0.50
const THREAT_RANGE := 40.0
const AHEAD := 18.0            # punto vigilado cuando no hay ninguna amenaza
const CHECK_INTERVAL := 0.25
const PEEK_HOLD := 0.35        # sigue asomado un instante tras el último disparo
const PARKED_SPEED := 1.0

var cover := Controller.new()
var _eval := Solver.create_eval_buffer()
var _ray := PhysicsRayQueryParameters3D.new()
var _player: CharacterBody3D = null
var _weapon: Node = null
var _peek_timer := 0.0
var _check_timer := 0.0


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	_weapon = _player.get_node_or_null(^"WeaponSystem")
	_ray.collision_mask = 1
	_ray.exclude = [_player.get_rid()]


## Balazo contra el jugador: la cobertura decide cuánto daño llega.
static func shoot(player, amount: float, impulse: Vector3, shooter_pos: Vector3) -> void:
	var node = player.get_node_or_null(^"PlayerCover")
	var damage := amount
	if node != null:
		damage = Resolver.compute_effective_damage(amount, node.cover, shooter_pos)
	if damage > 0.0:
		player.take_damage(damage, impulse, false)


func crouch_changed(crouched: bool) -> void:
	_leave()
	if crouched:
		_engage()


func _physics_process(delta: float) -> void:
	if not cover.in_cover:
		return
	_peek_timer = PEEK_HOLD if _wants_peek() else maxf(_peek_timer - delta, 0.0)
	cover.set_peeking(_peek_timer > 0.0)
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = CHECK_INTERVAL
		if not _still_covered():
			_leave()


func _wants_peek() -> bool:
	return _weapon != null and (_weapon._aiming or _weapon._fire_timer > 0.0)


func _engage() -> bool:
	var threat := _threat_point()
	var to_threat := threat - _player.global_position
	to_threat.y = 0.0
	if to_threat.length_squared() < 0.01:
		return false
	var reach := to_threat.normalized() * REACH
	var hit := _cast(_player.global_position, reach, LOW_RAY)
	if hit.is_empty():
		return false
	var height := 2.0 if not _cast(_player.global_position, reach, HIGH_RAY).is_empty() else 1.0
	var normal := Vector3(-hit.normal.x, 0.0, -hit.normal.z)
	var foot := Vector3(hit.position.x, _player.global_position.y, hit.position.z)
	Solver.evaluate_candidate_spot(_eval, foot, normal, height, _player.global_position, threat)
	if _eval[Solver.EvalIdx.VALID] < 0.5:
		return false
	var anchor := Vector3(_eval[Solver.EvalIdx.ANCHOR_X], _eval[Solver.EvalIdx.ANCHOR_Y],
		_eval[Solver.EvalIdx.ANCHOR_Z])
	_check_timer = CHECK_INTERVAL
	cover.engage_cover(Solver.classify_obstacle_height(height), anchor, normal)
	_apply_spread()
	return cover.in_cover


func _leave() -> void:
	cover.clear_cover()
	_peek_timer = 0.0
	_apply_spread()


func _apply_spread() -> void:
	if _weapon != null:
		_weapon._ads.cover_mult = cover.get_weapon_spread_multiplier()


## Se pierde al levantarse, alejarse, quedarse sin muro (el coche arrancó) o ser flanqueado.
func _still_covered() -> bool:
	if not _player.active or _player._dead or not _player.is_in_cover():
		return false
	if _player.global_position.distance_to(cover.anchor_pos) > LEAVE_DISTANCE:
		return false
	if _cast(cover.anchor_pos, cover.cover_normal, LOW_RAY).is_empty():
		return false
	var threat := _nearest_threat()
	return threat == null or cover.update_against_threat(threat.global_position)


## Primer obstáculo fijo. Personas y coches en marcha no sirven de parapeto.
func _cast(feet: Vector3, reach: Vector3, height: float) -> Dictionary:
	_ray.from = feet + Vector3.UP * height
	_ray.to = _ray.from + reach
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or hit.collider is CharacterBody3D:
		return {}
	if hit.collider is RigidBody3D and hit.collider.linear_velocity.length() > PARKED_SPEED:
		return {}
	return hit


func _threat_point() -> Vector3:
	var threat := _nearest_threat()
	if threat != null:
		return threat.global_position
	var camera := get_viewport().get_camera_3d()
	var facing: Node3D = camera if camera != null else _player
	var ahead := -facing.global_basis.z
	ahead.y = 0.0
	return _player.global_position + ahead.normalized() * AHEAD


## Policía más cercano. Sin búsqueda activa no hay amenaza que valga.
func _nearest_threat() -> Node3D:
	if get_node(^"/root/WantedManager").stars <= 0:
		return null
	var best: Node3D = null
	var best_distance := THREAT_RANGE
	for node in get_tree().get_nodes_in_group(&"peds_hostile"):
		var distance: float = node.global_position.distance_to(_player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best
