class_name HarborWaveSolver
extends RefCounted

const CityConfig := preload("res://scripts/world/city_config.gd")
const SEA_LEVEL_Y := 0.05
const SEAWALL_BLEND_M := 8.0
const FALLBACK_SHORE_X := 475.0

const W1_AMP := 0.22
const W1_KX := 0.19
const W1_KZ := 0.08
const W1_SPEED := 1.45

const W2_AMP := 0.11
const W2_KX := -0.14
const W2_KZ := 0.27
const W2_SPEED := 2.10

const W3_AMP := 0.045
const W3_KX := 0.36
const W3_KZ := -0.31
const W3_SPEED := 3.25

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func get_default_shore_x() -> float:
	return CityConfig.HARBOR_WATER_X

static func compute_shore_attenuation(world_x: float, shore_x: float) -> float:
	var wx := sanitize_float(world_x, 0.0)
	var sx := sanitize_float(shore_x, FALLBACK_SHORE_X)
	var dist_offshore := wx - sx
	if dist_offshore <= 0.0:
		return 0.0
	return clampf(dist_offshore / SEAWALL_BLEND_M, 0.15, 1.0)

static func is_in_water_zone(world_pos: Vector3, shore_x: float = FALLBACK_SHORE_X) -> bool:
	var wx := sanitize_float(world_pos.x, 0.0)
	var sx := sanitize_float(shore_x, FALLBACK_SHORE_X)
	return wx >= sx

static func sample_water_height(
	world_x: float,
	world_z: float,
	time_s: float,
	shore_x: float = FALLBACK_SHORE_X
) -> float:
	var wx := sanitize_float(world_x, 0.0)
	var wz := sanitize_float(world_z, 0.0)
	var t := sanitize_float(time_s, 0.0)
	var atten := compute_shore_attenuation(wx, shore_x)
	if atten <= 0.0:
		return SEA_LEVEL_Y
	var p1 := wx * W1_KX + wz * W1_KZ - t * W1_SPEED
	var p2 := wx * W2_KX + wz * W2_KZ - t * W2_SPEED
	var p3 := wx * W3_KX + wz * W3_KZ - t * W3_SPEED
	var wave_sum := sin(p1) * W1_AMP + sin(p2) * W2_AMP + sin(p3) * W3_AMP
	return SEA_LEVEL_Y + wave_sum * atten

static func sample_water_normal(
	world_x: float,
	world_z: float,
	time_s: float,
	shore_x: float = FALLBACK_SHORE_X
) -> Vector3:
	var wx := sanitize_float(world_x, 0.0)
	var wz := sanitize_float(world_z, 0.0)
	var t := sanitize_float(time_s, 0.0)
	var atten := compute_shore_attenuation(wx, shore_x)
	if atten <= 0.0:
		return Vector3.UP
	var p1 := wx * W1_KX + wz * W1_KZ - t * W1_SPEED
	var p2 := wx * W2_KX + wz * W2_KZ - t * W2_SPEED
	var p3 := wx * W3_KX + wz * W3_KZ - t * W3_SPEED
	var c1 := cos(p1) * W1_AMP
	var c2 := cos(p2) * W2_AMP
	var c3 := cos(p3) * W3_AMP
	var dh_dx := (c1 * W1_KX + c2 * W2_KX + c3 * W3_KX) * atten
	var dh_dz := (c1 * W1_KZ + c2 * W2_KZ + c3 * W3_KZ) * atten
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()

static func compute_submersion_depth(
	world_pos: Vector3,
	time_s: float,
	shore_x: float = FALLBACK_SHORE_X
) -> float:
	if not is_in_water_zone(world_pos, shore_x):
		return 0.0
	var wy := sanitize_float(world_pos.y, 0.0)
	var surface_y := sample_water_height(world_pos.x, world_pos.z, time_s, shore_x)
	return maxf(0.0, surface_y - wy)

static func compute_wake_intensity(speed_mps: float, submersion_m: float) -> float:
	var spd := maxf(0.0, sanitize_float(speed_mps, 0.0))
	var sub := maxf(0.0, sanitize_float(submersion_m, 0.0))
	if sub <= 0.01 or spd <= 0.25:
		return 0.0
	var depth_factor := clampf(sub / 0.65, 0.2, 1.0)
	var speed_factor := clampf(spd / 14.0, 0.0, 1.0)
	return depth_factor * speed_factor
