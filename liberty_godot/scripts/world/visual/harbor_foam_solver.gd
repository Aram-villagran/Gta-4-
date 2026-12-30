class_name HarborFoamSolver
extends RefCounted

const PUERTO_SHORE_X := 475.0
const SHORE_BAND_WIDTH_M := 14.0
const MAX_FOAM_INTENSITY := 1.0

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func evaluate_foam_intensity(
	world_x: float,
	world_z: float,
	time_s: float,
	wave_height_m: float,
	wave_amp_m: float = 0.24
) -> float:
	var wx := sanitize_float(world_x, PUERTO_SHORE_X + 30.0)
	var wz := sanitize_float(world_z, 0.0)
	var t := sanitize_float(time_s, 0.0)
	var amp := maxf(0.05, sanitize_float(wave_amp_m, 0.24))
	var h := sanitize_float(wave_height_m, 0.0)
	var shore_dist := maxf(0.0, wx - PUERTO_SHORE_X)
	var shore_band := clampf(1.0 - shore_dist / SHORE_BAND_WIDTH_M, 0.0, 1.0)
	var surf_pulse := 0.55 + 0.45 * sin(shore_dist * 1.15 - t * 2.4)
	var shore_foam := shore_band * surf_pulse * 0.92
	var crest_norm := clampf((h / amp) * 0.5 + 0.5, 0.0, 1.0)
	var ripple := 0.5 + 0.5 * sin(wx * 0.65 + wz * 0.45 + t * 1.5)
	var crest_foam := clampf((crest_norm - 0.52) / 0.48, 0.0, 1.0) * (0.45 + 0.55 * ripple) * 0.72
	return clampf(shore_foam + crest_foam, 0.0, MAX_FOAM_INTENSITY)

static func apply_shader_uniforms(
	mat: ShaderMaterial,
	time_s: float,
	wave_amp_m: float = 0.24,
	foam_boost: float = 1.65
) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("u_time_s", sanitize_float(time_s, 0.0))
	mat.set_shader_parameter("u_wave_amp", maxf(0.02, sanitize_float(wave_amp_m, 0.24)))
	mat.set_shader_parameter("u_foam_boost", clampf(sanitize_float(foam_boost, 1.65), 0.5, 3.0))
