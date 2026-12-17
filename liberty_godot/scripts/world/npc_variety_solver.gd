class_name NpcVarietySolver
extends RefCounted

enum Role {
CIVILIAN,
COMMUTER,
WORKER,
VENDOR,
SHOPPER
}

const ROLE_COUNT := 5
const OUTFIT_COUNT := 12

static func _hash_npc(seed_val: int, npc_id: int) -> int:
	var h := seed_val ^ (npc_id * 1103515245 + 12345)
	h = (h ^ (h >> 15)) * 2246822519
	h = h ^ (h >> 13)
	return abs(h)

static func solve_role(seed_val: int, npc_id: int, district_tier: int) -> int:
	var tier := clampi(district_tier, 0, 2)
	var h := _hash_npc(seed_val, npc_id)
	var roll := h % 100
	if tier == 0:
		if roll < 55:
			return Role.WORKER
		if roll < 80:
			return Role.CIVILIAN
		return Role.VENDOR
	elif tier == 1:
		if roll < 35:
			return Role.CIVILIAN
		if roll < 65:
			return Role.SHOPPER
		if roll < 85:
			return Role.COMMUTER
		return Role.VENDOR
	else:
		if roll < 50:
			return Role.COMMUTER
		if roll < 80:
			return Role.SHOPPER
		return Role.CIVILIAN

static func solve_outfit_index(seed_val: int, npc_id: int) -> int:
	return _hash_npc(seed_val + 31, npc_id) % OUTFIT_COUNT

static func solve_walk_speed(seed_val: int, npc_id: int, role: int) -> float:
	var h := _hash_npc(seed_val + 79, npc_id)
	var jitter := float(h % 100) * 0.004
	match role:
		Role.COMMUTER:
			return 1.45 + jitter
		Role.WORKER:
			return 1.25 + jitter
		Role.VENDOR:
			return 0.90 + jitter
		Role.SHOPPER:
			return 1.05 + jitter
	return 1.15 + jitter
