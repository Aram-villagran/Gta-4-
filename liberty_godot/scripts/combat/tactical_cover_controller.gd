class_name TacticalCoverController
extends RefCounted

const Solver := preload("res://scripts/combat/cover_spot_solver.gd")

const EXPOSURE_OPEN := 1.0
const EXPOSURE_PEEKING := 0.46
const EXPOSURE_TUCKED := 0.12
const SPREAD_MULT_COVER := 0.68
const SPREAD_MULT_OPEN := 1.0
const FLANK_BREAK_COS := 0.42
const MIN_SQUAD_SPACING_M := 2.20

var in_cover: bool = false
var is_peeking: bool = false
var cover_type: int = Solver.CoverType.NONE
var anchor_pos: Vector3 = Vector3.ZERO
var peek_pos: Vector3 = Vector3.ZERO
var cover_normal: Vector3 = Vector3.FORWARD
var peek_side: float = 1.0

func engage_cover(
	c_type: int,
	new_anchor: Vector3,
	new_normal: Vector3,
	side: float = 1.0
) -> bool:
	if c_type == Solver.CoverType.NONE:
		clear_cover()
		return false
	var n := Solver.sanitize_vec3(new_normal, Vector3.FORWARD)
	if n.length_squared() < 0.0001:
		clear_cover()
		return false
	in_cover = true
	is_peeking = false
	cover_type = c_type
	anchor_pos = Solver.sanitize_vec3(new_anchor)
	cover_normal = Vector3(n.x, 0.0, n.z).normalized()
	peek_side = -1.0 if side < 0.0 else 1.0
	peek_pos = anchor_pos + Solver.compute_peek_offset(c_type, cover_normal, peek_side)
	return true

func set_peeking(want_peek: bool) -> void:
	if not in_cover:
		is_peeking = false
		return
	is_peeking = want_peek

func clear_cover() -> void:
	in_cover = false
	is_peeking = false
	cover_type = Solver.CoverType.NONE

func update_against_threat(threat_pos: Vector3) -> bool:
	if not in_cover:
		return false
	var tp := Solver.sanitize_vec3(threat_pos)
	var to_threat := Vector3(tp.x - anchor_pos.x, 0.0, tp.z - anchor_pos.z)
	if to_threat.length_squared() < 0.01:
		clear_cover()
		return false
	var prot_cos := cover_normal.dot(to_threat.normalized())
	if prot_cos < FLANK_BREAK_COS:
		clear_cover()
		return false
	return true

func get_active_stance_position() -> Vector3:
	if not in_cover:
		return anchor_pos
	return peek_pos if is_peeking else anchor_pos

func get_exposure_factor() -> float:
	if not in_cover:
		return EXPOSURE_OPEN
	return EXPOSURE_PEEKING if is_peeking else EXPOSURE_TUCKED

func get_weapon_spread_multiplier() -> float:
	if not in_cover:
		return SPREAD_MULT_OPEN
	return SPREAD_MULT_COVER

static func is_spot_available_for_squad(
	candidate_anchor: Vector3,
	occupied_anchors: PackedVector3Array,
	occupied_count: int
) -> bool:
	var limit := mini(occupied_count, occupied_anchors.size())
	var min_d2 := MIN_SQUAD_SPACING_M * MIN_SQUAD_SPACING_M
	for i in range(limit):
		if candidate_anchor.distance_squared_to(occupied_anchors[i]) < min_d2:
			return false
	return true
