class_name TrafficLodTierSolver
extends RefCounted

## Deterministic O(1) per-vehicle LOD tier selector with distance hysteresis
## and hard active-tier budgets (40 FULL + 60 SIMPLIFIED per PERFORMANCE.md).

enum Tier {
	FULL = 0,
	SIMPLIFIED = 1,
	INTERVAL = 2,
	DATA = 3,
}

const FULL_ENTER_DIST: float = 55.0
const FULL_EXIT_DIST: float = 62.0
const SIMPLIFIED_ENTER_DIST: float = 130.0
const SIMPLIFIED_EXIT_DIST: float = 142.0
const INTERVAL_ENTER_DIST: float = 240.0
const INTERVAL_EXIT_DIST: float = 255.0

var max_full_budget: int = 40
var max_simplified_budget: int = 60
var _used_full: int = 0
var _used_simplified: int = 0


func begin_frame(full_cap: int = 40, simplified_cap: int = 60) -> void:
	max_full_budget = maxi(1, full_cap)
	max_simplified_budget = maxi(0, simplified_cap)
	_used_full = 0
	_used_simplified = 0


func evaluate_tier(distance_m: float, prev_tier: int, force_full: bool = false) -> int:
	var desired: int = _compute_desired_tier(distance_m, prev_tier, force_full)
	if desired == Tier.FULL:
		if _used_full < max_full_budget:
			_used_full += 1
			return Tier.FULL
		desired = Tier.SIMPLIFIED
	if desired == Tier.SIMPLIFIED:
		if _used_simplified < max_simplified_budget:
			_used_simplified += 1
			return Tier.SIMPLIFIED
		return Tier.INTERVAL
	return desired


func get_used_full() -> int:
	return _used_full


func get_used_simplified() -> int:
	return _used_simplified


func _compute_desired_tier(distance_m: float, prev_tier: int, force_full: bool) -> int:
	if force_full:
		return Tier.FULL
	var full_limit: float = FULL_EXIT_DIST if prev_tier == Tier.FULL else FULL_ENTER_DIST
	if distance_m <= full_limit:
		return Tier.FULL
	var simp_limit: float = (
		SIMPLIFIED_EXIT_DIST if prev_tier <= Tier.SIMPLIFIED else SIMPLIFIED_ENTER_DIST
	)
	if distance_m <= simp_limit:
		return Tier.SIMPLIFIED
	var int_limit: float = (
		INTERVAL_EXIT_DIST if prev_tier <= Tier.INTERVAL else INTERVAL_ENTER_DIST
	)
	if distance_m <= int_limit:
		return Tier.INTERVAL
	return Tier.DATA
