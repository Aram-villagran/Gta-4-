class_name VehicleGlassState
extends RefCounted

enum Pane {
	WINDSHIELD = 0,
	REAR_WINDOW = 1,
	LEFT_GLASS = 2,
	RIGHT_GLASS = 3
}

enum Condition {
	INTACT = 0,
	CRACKED = 1,
	SHATTERED = 2
}

const PANE_COUNT := 4
const CRACK_THRESHOLD := 0.35
const SHATTER_THRESHOLD := 0.75
const PANE_REACH_M := 1.85
const IMPULSE_TO_STRESS := 0.00024

static func create_glass_stress() -> PackedFloat32Array:
	var arr := PackedFloat32Array()
	arr.resize(PANE_COUNT)
	arr.fill(0.0)
	return arr

static func pane_anchor_local(pane: int, half_extents: Vector3) -> Vector3:
	var hx := maxf(0.2, VehicleZoneDamage.sanitize_float(half_extents.x, 0.95))
	var hy := maxf(0.2, VehicleZoneDamage.sanitize_float(half_extents.y, 0.72))
	var hz := maxf(0.5, VehicleZoneDamage.sanitize_float(half_extents.z, 2.25))
	match pane:
		Pane.WINDSHIELD:
			return Vector3(0.0, hy * 0.65, -hz * 0.38)
		Pane.REAR_WINDOW:
			return Vector3(0.0, hy * 0.65, hz * 0.42)
		Pane.LEFT_GLASS:
			return Vector3(-hx * 0.92, hy * 0.55, 0.0)
		_:
			return Vector3(hx * 0.92, hy * 0.55, 0.0)

static func get_pane_condition(stress_value: float) -> int:
	var s := VehicleZoneDamage.sanitize_float(stress_value, 0.0)
	if s >= SHATTER_THRESHOLD:
		return Condition.SHATTERED
	if s >= CRACK_THRESHOLD:
		return Condition.CRACKED
	return Condition.INTACT

static func apply_impact_to_glass(
	stress: PackedFloat32Array,
	local_pos: Vector3,
	impulse_mag: float,
	half_extents: Vector3 = Vector3(0.95, 0.72, 2.25)
) -> int:
	if stress.size() < PANE_COUNT:
		return 0
	var imp := maxf(0.0, VehicleZoneDamage.sanitize_float(impulse_mag, 0.0))
	if imp < VehicleZoneDamage.MIN_IMPULSE_N:
		return 0
	var lx := VehicleZoneDamage.sanitize_float(local_pos.x, 0.0)
	var ly := VehicleZoneDamage.sanitize_float(local_pos.y, 0.0)
	var lz := VehicleZoneDamage.sanitize_float(local_pos.z, 0.0)
	var clean_pos := Vector3(lx, ly, lz)
	var base_energy := (imp - VehicleZoneDamage.MIN_IMPULSE_N) * IMPULSE_TO_STRESS
	var shattered_mask := 0
	for p in range(PANE_COUNT):
		var was_shattered := stress[p] >= SHATTER_THRESHOLD
		var anchor := pane_anchor_local(p, half_extents)
		var dist := clean_pos.distance_to(anchor)
		if dist < PANE_REACH_M:
			var falloff := 1.0 - (dist / PANE_REACH_M)
			stress[p] = minf(1.0, stress[p] + base_energy * falloff)
			if not was_shattered and stress[p] >= SHATTER_THRESHOLD:
				shattered_mask |= (1 << p)
	return shattered_mask

static func count_shattered(stress: PackedFloat32Array) -> int:
	var count := 0
	var limit := mini(stress.size(), PANE_COUNT)
	for p in range(limit):
		if stress[p] >= SHATTER_THRESHOLD:
			count += 1
	return count

static func reset_glass(stress: PackedFloat32Array) -> void:
	if stress.size() >= PANE_COUNT:
		stress.fill(0.0)
