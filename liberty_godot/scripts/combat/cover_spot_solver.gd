class_name CoverSpotSolver
extends RefCounted

enum CoverType {
	NONE = 0,
	LOW_CROUCH = 1,
	HIGH_CORNER = 2
}

enum EvalIdx {
	VALID = 0,
	SCORE = 1,
	ANCHOR_X = 2,
	ANCHOR_Y = 3,
	ANCHOR_Z = 4,
	PEEK_X = 5,
	PEEK_Y = 6,
	PEEK_Z = 7
}

const EVAL_BUFFER_SIZE := 8
const MIN_LOW_HEIGHT_M := 0.65
const HIGH_COVER_THRESHOLD_M := 1.40
const STANDOFF_OFFSET_M := 0.55
const SIDE_PEEK_OFFSET_M := 0.68
const LOW_PEEK_RISE_M := 0.44
const MIN_PROTECTION_COS := 0.55
const MIN_THREAT_DIST_M := 3.2
const OPTIMAL_THREAT_DIST_M := 18.0
const MAX_THREAT_DIST_M := 65.0

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func sanitize_vec3(v: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return Vector3(
		sanitize_float(v.x, fallback.x),
		sanitize_float(v.y, fallback.y),
		sanitize_float(v.z, fallback.z)
	)

static func create_eval_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(EVAL_BUFFER_SIZE)
	buf.fill(0.0)
	return buf

static func classify_obstacle_height(height_m: float) -> int:
	var h := sanitize_float(height_m, 0.0)
	if h < MIN_LOW_HEIGHT_M:
		return CoverType.NONE
	if h < HIGH_COVER_THRESHOLD_M:
		return CoverType.LOW_CROUCH
	return CoverType.HIGH_CORNER

static func compute_peek_offset(
	cover_type: int,
	cover_normal: Vector3,
	peek_side: float = 1.0
) -> Vector3:
	var n := sanitize_vec3(cover_normal, Vector3.FORWARD)
	if n.length_squared() < 0.0001:
		n = Vector3.FORWARD
	else:
		n = n.normalized()
	if cover_type == CoverType.LOW_CROUCH:
		return Vector3(0.0, LOW_PEEK_RISE_M, 0.0)
	if cover_type == CoverType.HIGH_CORNER:
		var side_sign := -1.0 if peek_side < 0.0 else 1.0
		var tangent := Vector3(-n.z, 0.0, n.x).normalized()
		return tangent * (SIDE_PEEK_OFFSET_M * side_sign)
	return Vector3.ZERO

static func evaluate_candidate_spot(
	out_buf: PackedFloat32Array,
	wall_point: Vector3,
	cover_normal: Vector3,
	obstacle_height_m: float,
	actor_pos: Vector3,
	threat_pos: Vector3,
	peek_side: float = 1.0
) -> void:
	if out_buf.size() < EVAL_BUFFER_SIZE:
		return
	out_buf.fill(0.0)
	var c_type := classify_obstacle_height(obstacle_height_m)
	if c_type == CoverType.NONE:
		return
	var wp := sanitize_vec3(wall_point)
	var ap := sanitize_vec3(actor_pos)
	var tp := sanitize_vec3(threat_pos)
	var n := sanitize_vec3(cover_normal, Vector3.FORWARD)
	if n.length_squared() < 0.0001:
		return
	n = Vector3(n.x, 0.0, n.z).normalized()
	var anchor := wp - n * STANDOFF_OFFSET_M
	var to_threat := Vector3(tp.x - anchor.x, 0.0, tp.z - anchor.z)
	var dist_threat := to_threat.length()
	if dist_threat < MIN_THREAT_DIST_M or dist_threat > MAX_THREAT_DIST_M:
		return
	var prot_cos := n.dot(to_threat / dist_threat)
	if prot_cos < MIN_PROTECTION_COS:
		return
	var score := _score(prot_cos, ap.distance_to(anchor), dist_threat, c_type)
	_write_spot(out_buf, score, anchor, anchor + compute_peek_offset(c_type, n, peek_side))

static func _score(prot_cos: float, dist_actor: float, dist_threat: float, c_type: int) -> float:
	var prox_score := clampf(1.0 - (dist_actor / 24.0), 0.0, 1.0)
	var range_score := clampf(1.0 - absf(dist_threat - OPTIMAL_THREAT_DIST_M) / 45.0, 0.15, 1.0)
	var height_bonus := 0.12 if c_type == CoverType.HIGH_CORNER else 0.04
	return clampf(prot_cos * 0.48 + prox_score * 0.28 + range_score * 0.16 + height_bonus, 0.0, 1.0)

static func _write_spot(
	out_buf: PackedFloat32Array,
	score: float,
	anchor: Vector3,
	peek_pos: Vector3
) -> void:
	out_buf[EvalIdx.VALID] = 1.0
	out_buf[EvalIdx.SCORE] = score
	out_buf[EvalIdx.ANCHOR_X] = anchor.x
	out_buf[EvalIdx.ANCHOR_Y] = anchor.y
	out_buf[EvalIdx.ANCHOR_Z] = anchor.z
	out_buf[EvalIdx.PEEK_X] = peek_pos.x
	out_buf[EvalIdx.PEEK_Y] = peek_pos.y
	out_buf[EvalIdx.PEEK_Z] = peek_pos.z
