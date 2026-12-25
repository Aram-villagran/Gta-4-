class_name CoverFireResolver
extends RefCounted

const Solver := preload("res://scripts/combat/cover_spot_solver.gd")
const Controller := preload("res://scripts/combat/tactical_cover_controller.gd")

const FRIENDLY_CORRIDOR_RADIUS_M := 0.85

static func is_shot_blocked_by_cover(
	shooter_pos: Vector3,
	target_anchor: Vector3,
	cover_normal: Vector3,
	cover_type: int,
	is_peeking: bool
) -> bool:
	if cover_type == Solver.CoverType.NONE or is_peeking:
		return false
	return is_shot_frontal(shooter_pos, target_anchor, cover_normal)

## El tirador está al otro lado del parapeto, no en un flanco ni a la espalda.
static func is_shot_frontal(
	shooter_pos: Vector3,
	target_anchor: Vector3,
	cover_normal: Vector3
) -> bool:
	var sp := Solver.sanitize_vec3(shooter_pos)
	var tp := Solver.sanitize_vec3(target_anchor)
	var n := Solver.sanitize_vec3(cover_normal, Vector3.FORWARD)
	if n.length_squared() < 0.0001:
		return false
	n = Vector3(n.x, 0.0, n.z).normalized()
	var to_shooter := Vector3(sp.x - tp.x, 0.0, sp.z - tp.z)
	if to_shooter.length_squared() < 0.01:
		return false
	return n.dot(to_shooter.normalized()) >= Solver.MIN_PROTECTION_COS

static func compute_effective_damage(
	base_damage: float,
	controller: Controller,
	shooter_pos: Vector3
) -> float:
	var dmg := maxf(0.0, Solver.sanitize_float(base_damage, 0.0))
	if controller == null or not controller.in_cover:
		return dmg
	if not is_shot_frontal(shooter_pos, controller.anchor_pos, controller.cover_normal):
		return dmg
	if is_shot_blocked_by_cover(
		shooter_pos,
		controller.anchor_pos,
		controller.cover_normal,
		controller.cover_type,
		controller.is_peeking
	):
		return 0.0
	return dmg * controller.get_exposure_factor()

static func is_line_of_fire_clear(
	shooter_pos: Vector3,
	target_pos: Vector3,
	allies: PackedVector3Array,
	ally_count: int
) -> bool:
	var sp := Solver.sanitize_vec3(shooter_pos)
	var tp := Solver.sanitize_vec3(target_pos)
	var seg := tp - sp
	var seg_len2 := seg.length_squared()
	if seg_len2 < 0.01:
		return true
	var limit := mini(ally_count, allies.size())
	var r2 := FRIENDLY_CORRIDOR_RADIUS_M * FRIENDLY_CORRIDOR_RADIUS_M
	for i in range(limit):
		var ap := allies[i]
		var t := clampf((ap - sp).dot(seg) / seg_len2, 0.0, 1.0)
		var closest := sp + seg * t
		if ap.distance_squared_to(closest) < r2:
			return false
	return true
