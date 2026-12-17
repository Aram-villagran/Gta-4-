class_name PropDensitySolver
extends RefCounted

enum PropKind {
STREETLIGHT,
TRASH_BIN,
BENCH,
BOLLARD,
PLANTER,
CRATE_STACK
}

const PROP_KIND_COUNT := 6

static func _hash_block(seed_val: int, block_id: int) -> int:
	var h := seed_val ^ (block_id * 2654435761)
	h = (h ^ (h >> 16)) * 2246822507
	h = h ^ (h >> 13)
	return abs(h)

static func solve_density_budget(district_tier: int, block_area_m2: float) -> int:
	var tier := clampi(district_tier, 0, 2)
	var area := maxf(0.0, block_area_m2)
	var per_100m2 := 2.0
	if tier == 1:
		per_100m2 = 3.5
	elif tier == 2:
		per_100m2 = 5.0
	return clampi(int(round(area * 0.01 * per_100m2)), 1, 64)

static func solve_prop_kind(seed_val: int, block_id: int, slot_index: int, district_tier: int) -> int:
	var tier := clampi(district_tier, 0, 2)
	var h := _hash_block(seed_val + slot_index * 97, block_id)
	var roll := h % 100
	if tier == 0:
		if roll < 45:
			return PropKind.CRATE_STACK
		if roll < 75:
			return PropKind.STREETLIGHT
		return PropKind.TRASH_BIN
	elif tier == 1:
		if roll < 30:
			return PropKind.STREETLIGHT
		if roll < 55:
			return PropKind.BENCH
		if roll < 80:
			return PropKind.TRASH_BIN
		return PropKind.BOLLARD
	else:
		if roll < 30:
			return PropKind.PLANTER
		if roll < 60:
			return PropKind.STREETLIGHT
		if roll < 80:
			return PropKind.BOLLARD
		return PropKind.BENCH
