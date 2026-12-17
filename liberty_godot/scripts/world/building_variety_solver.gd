class_name BuildingVarietySolver
extends RefCounted

enum Archetype {
COMMERCIAL_LOW,
COMMERCIAL_MID,
RESIDENTIAL_LOW,
RESIDENTIAL_HIGH,
INDUSTRIAL_WAREHOUSE,
CIVIC_PLAZA
}

const ARCHETYPE_COUNT := 6
const PALETTE_COUNT := 8

static func _hash_int(seed_val: int, x: int, z: int) -> int:
	var h := seed_val ^ (x * 374761393) ^ (z * 668265263)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return abs(h)

static func solve_archetype(seed_val: int, grid_x: int, grid_z: int, district_tier: int) -> int:
	var tier := clampi(district_tier, 0, 2)
	var h := _hash_int(seed_val, grid_x, grid_z)
	var roll := h % 100
	if tier == 0:
		if roll < 50:
			return Archetype.INDUSTRIAL_WAREHOUSE
		if roll < 85:
			return Archetype.RESIDENTIAL_LOW
		return Archetype.COMMERCIAL_LOW
	elif tier == 1:
		if roll < 40:
			return Archetype.RESIDENTIAL_LOW
		if roll < 75:
			return Archetype.COMMERCIAL_LOW
		if roll < 92:
			return Archetype.COMMERCIAL_MID
		return Archetype.CIVIC_PLAZA
	else:
		if roll < 45:
			return Archetype.COMMERCIAL_MID
		if roll < 80:
			return Archetype.RESIDENTIAL_HIGH
		return Archetype.CIVIC_PLAZA

static func solve_floors(seed_val: int, grid_x: int, grid_z: int, archetype: int) -> int:
	var h := _hash_int(seed_val + 17, grid_x, grid_z)
	match archetype:
		Archetype.INDUSTRIAL_WAREHOUSE:
			return 1 + (h % 2)
		Archetype.RESIDENTIAL_LOW:
			return 1 + (h % 3)
		Archetype.COMMERCIAL_LOW:
			return 2 + (h % 3)
		Archetype.COMMERCIAL_MID:
			return 4 + (h % 6)
		Archetype.RESIDENTIAL_HIGH:
			return 6 + (h % 10)
		Archetype.CIVIC_PLAZA:
			return 1 + (h % 2)
	return 1

static func solve_palette_index(seed_val: int, grid_x: int, grid_z: int) -> int:
	return _hash_int(seed_val + 53, grid_x, grid_z) % PALETTE_COUNT
