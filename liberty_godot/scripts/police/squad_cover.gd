extends RefCounted
## CÓDIGO 4+: el oficial busca un muro bajo desde el que disparar, sin amontonarse con
## los demás, y no dispara si tiene a un compañero en la línea de tiro.

const Solver := preload("res://scripts/combat/cover_spot_solver.gd")
const Controller := preload("res://scripts/combat/tactical_cover_controller.gd")
const Resolver := preload("res://scripts/combat/cover_fire_resolver.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")

const MIN_STARS := 4
const SEARCH_INTERVAL := 0.5
const SEARCH_RADIUS := 6.0
const RAYS := 5
## Rayos paralelos: pegado al muro, un abanico solo vería el puesto ya ocupado.
const RAY_STEP := 1.2
## Alturas desde el centro de la cápsula (0,95 m): 0,7 y 1,25 m sobre el suelo.
const LOW_RAY := -0.25
## shortcut: solo muros bajos (hasta 1,25 m), las esquinas altas
## necesitan que el oficial sepa asomarse de lado.
const MUZZLE_RAY := 0.30
const ARRIVE_DISTANCE := 0.4
const ARRIVE_TIMEOUT := 4.0
const RETRY_DELAY := 3.0
const CHEST := 1.1
const MAX_SQUAD := 16

var cover := Controller.new()
var velocity := Vector3.ZERO
var _eval := Solver.create_eval_buffer()
var _ray := PhysicsRayQueryParameters3D.new()
var _points := PackedVector3Array()
var _search_timer := randf() * SEARCH_INTERVAL
var _travel_time := 0.0


func _init() -> void:
	_points.resize(MAX_SQUAD)
	_ray.collision_mask = 1


## Devuelve true si la cobertura manda sobre el movimiento, con la marcha en `velocity`.
## `target` es null cuando el oficial no ve al jugador.
func step(officer: CharacterBody3D, target, stars: int, max_range: float, speed: float,
		delta: float) -> bool:
	if stars < MIN_STARS or target == null:
		cover.clear_cover()
		return false
	if cover.in_cover:
		return _hold(officer, target.global_position, max_range, speed, delta)
	_search_timer -= delta
	if _search_timer > 0.0:
		return false
	_search_timer = SEARCH_INTERVAL
	return _search(officer, target.global_position, max_range)


## Ningún otro oficial vivo dentro del pasillo de tiro.
func line_clear(officer: Node3D, from: Vector3, to: Vector3) -> bool:
	var count := 0
	for other in officer.get_tree().get_nodes_in_group(&"police_officers"):
		if other == officer or count >= MAX_SQUAD:
			continue
		_points[count] = other.global_position + Vector3.UP * CHEST
		count += 1
	return Resolver.is_line_of_fire_clear(from, to, _points, count)


func _hold(officer: CharacterBody3D, target: Vector3, max_range: float, speed: float,
		delta: float) -> bool:
	if cover.anchor_pos.distance_to(target) > max_range or not cover.update_against_threat(target):
		cover.clear_cover()
		return false
	var to_anchor := cover.anchor_pos - officer.global_position
	to_anchor.y = 0.0
	velocity = Vector3.ZERO
	if to_anchor.length() <= ARRIVE_DISTANCE:
		_travel_time = 0.0
		return true
	_travel_time += delta
	if _travel_time > ARRIVE_TIMEOUT:
		cover.clear_cover()
		_search_timer = RETRY_DELAY
		return false
	velocity = to_anchor.normalized() * speed
	return true


func _search(officer: CharacterBody3D, target: Vector3, max_range: float) -> bool:
	var forward := target - officer.global_position
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		return false
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP) * RAY_STEP
	var claimed := _collect_claimed(officer)
	var best_score := 0.0
	var best_anchor := Vector3.ZERO
	var best_normal := Vector3.ZERO
	for i in RAYS:
		var normal := _probe(officer, side * (i - (RAYS - 1) * 0.5), forward, target)
		if _eval[Solver.EvalIdx.SCORE] <= best_score:
			continue
		var anchor := Vector3(_eval[Solver.EvalIdx.ANCHOR_X], _eval[Solver.EvalIdx.ANCHOR_Y],
			_eval[Solver.EvalIdx.ANCHOR_Z])
		if anchor.distance_to(target) > max_range or CityConfig.over_water(anchor, 0.5) \
				or not Controller.is_spot_available_for_squad(anchor, _points, claimed):
			continue
		best_score = _eval[Solver.EvalIdx.SCORE]
		best_anchor = anchor
		best_normal = normal
	if best_score <= 0.0:
		return false
	_travel_time = 0.0
	velocity = Vector3.ZERO
	return cover.engage_cover(Solver.CoverType.LOW_CROUCH, best_anchor, best_normal)


## Evalúa en `_eval` el muro que haya delante de ese desvío y devuelve su normal hacia dentro.
func _probe(officer: CharacterBody3D, offset: Vector3, direction: Vector3,
		target: Vector3) -> Vector3:
	_eval.fill(0.0)
	var hit := _cast(officer, offset + Vector3.UP * LOW_RAY, direction)
	if hit.is_empty() or hit.collider is CharacterBody3D or hit.collider is RigidBody3D:
		return Vector3.ZERO
	if not _cast(officer, offset + Vector3.UP * MUZZLE_RAY, direction).is_empty():
		return Vector3.ZERO
	var normal := Vector3(-hit.normal.x, 0.0, -hit.normal.z)
	var foot := Vector3(hit.position.x, officer.global_position.y, hit.position.z)
	Solver.evaluate_candidate_spot(_eval, foot, normal, 1.0, officer.global_position, target)
	return normal


func _cast(officer: CharacterBody3D, offset: Vector3, direction: Vector3) -> Dictionary:
	_ray.from = officer.global_position + offset
	_ray.to = _ray.from + direction * SEARCH_RADIUS
	return officer.get_world_3d().direct_space_state.intersect_ray(_ray)


func _collect_claimed(officer: Node3D) -> int:
	var count := 0
	for other in officer.get_tree().get_nodes_in_group(&"police_officers"):
		var squad = other.get("_squad")
		if other == officer or squad == null or not squad.cover.in_cover or count >= MAX_SQUAD:
			continue
		_points[count] = squad.cover.anchor_pos
		count += 1
	return count
