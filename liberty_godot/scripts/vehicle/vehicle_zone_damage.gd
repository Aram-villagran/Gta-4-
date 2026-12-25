class_name VehicleZoneDamage
extends RefCounted

enum Zone {
	FRONT_BUMPER = 0,
	REAR_BUMPER = 1,
	HOOD_ENGINE = 2,
	TRUNK = 3,
	LEFT_SIDE = 4,
	RIGHT_SIDE = 5
}

const ZONE_COUNT := 6
const IMPULSE_TO_DAMAGE := 0.00018
const MIN_IMPULSE_N := 450.0
const MAX_STEER_PULL := 0.28
const MIN_POWER_FACTOR := 0.35

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func create_zone_array() -> PackedFloat32Array:
	var arr := PackedFloat32Array()
	arr.resize(ZONE_COUNT)
	arr.fill(0.0)
	return arr

static func classify_local_impact(
	local_pos: Vector3,
	half_extents: Vector3 = Vector3(0.95, 0.72, 2.25)
) -> int:
	var lx := sanitize_float(local_pos.x, 0.0)
	var ly := sanitize_float(local_pos.y, 0.0)
	var lz := sanitize_float(local_pos.z, 0.0)
	var hx := maxf(0.2, sanitize_float(half_extents.x, 0.95))
	var hy := maxf(0.2, sanitize_float(half_extents.y, 0.72))
	var hz := maxf(0.5, sanitize_float(half_extents.z, 2.25))
	var nx := lx / hx
	var ny := ly / hy
	var nz := lz / hz
	if absf(nz) >= absf(nx):
		if nz <= 0.0:
			return Zone.HOOD_ENGINE if ny > 0.15 else Zone.FRONT_BUMPER
		return Zone.TRUNK if ny > 0.15 else Zone.REAR_BUMPER
	return Zone.LEFT_SIDE if nx < 0.0 else Zone.RIGHT_SIDE

static func _apply_neighbor_splash(zones: PackedFloat32Array, zone: int, delta: float) -> void:
	if delta <= 0.15:
		return
	var splash := delta * 0.25
	if zone == Zone.FRONT_BUMPER:
		zones[Zone.HOOD_ENGINE] = minf(1.0, zones[Zone.HOOD_ENGINE] + splash)
	elif zone == Zone.HOOD_ENGINE:
		zones[Zone.FRONT_BUMPER] = minf(1.0, zones[Zone.FRONT_BUMPER] + splash)
	elif zone == Zone.REAR_BUMPER:
		zones[Zone.TRUNK] = minf(1.0, zones[Zone.TRUNK] + splash)
	elif zone == Zone.TRUNK:
		zones[Zone.REAR_BUMPER] = minf(1.0, zones[Zone.REAR_BUMPER] + splash)

static func apply_impact_impulse(
	zones: PackedFloat32Array,
	local_pos: Vector3,
	impulse_mag: float,
	half_extents: Vector3 = Vector3(0.95, 0.72, 2.25)
) -> Dictionary:
	if zones.size() < ZONE_COUNT:
		return {"zone": 0, "delta": 0.0, "zone_damage": 0.0}
	var imp := maxf(0.0, sanitize_float(impulse_mag, 0.0))
	var zone := classify_local_impact(local_pos, half_extents)
	if imp < MIN_IMPULSE_N:
		return {"zone": zone, "delta": 0.0, "zone_damage": zones[zone]}
	var delta := clampf((imp - MIN_IMPULSE_N) * IMPULSE_TO_DAMAGE, 0.0, 0.65)
	zones[zone] = minf(1.0, zones[zone] + delta)
	_apply_neighbor_splash(zones, zone, delta)
	return {"zone": zone, "delta": delta, "zone_damage": zones[zone]}

static func compute_mechanical_penalties(zones: PackedFloat32Array) -> Dictionary:
	if zones.size() < ZONE_COUNT:
		return {
			"steer_pull": 0.0,
			"engine_power_mult": 1.0,
			"radiator_leaking": false,
			"trunk_unlatched": false,
			"overall_integrity": 1.0
		}
	var side_diff := zones[Zone.RIGHT_SIDE] - zones[Zone.LEFT_SIDE]
	var steer_pull := clampf(side_diff * MAX_STEER_PULL, -MAX_STEER_PULL, MAX_STEER_PULL)
	var engine_wear := clampf(zones[Zone.HOOD_ENGINE] * 0.85 + zones[Zone.FRONT_BUMPER] * 0.15, 0.0, 1.0)
	var power_mult := lerpf(1.0, MIN_POWER_FACTOR, engine_wear)
	var sum_dmg := 0.0
	for i in range(ZONE_COUNT):
		sum_dmg += zones[i]
	var integrity := clampf(1.0 - (sum_dmg / float(ZONE_COUNT)), 0.0, 1.0)
	return {
		"steer_pull": steer_pull,
		"engine_power_mult": power_mult,
		"radiator_leaking": zones[Zone.HOOD_ENGINE] >= 0.55,
		"trunk_unlatched": zones[Zone.TRUNK] >= 0.65,
		"overall_integrity": integrity
	}

static func reset_zones(zones: PackedFloat32Array) -> void:
	if zones.size() >= ZONE_COUNT:
		zones.fill(0.0)
