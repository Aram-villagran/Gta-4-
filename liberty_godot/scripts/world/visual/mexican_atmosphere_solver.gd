class_name MexicanAtmosphereSolver
extends RefCounted

enum OutIdx {
	SUN_PITCH_DEG = 0,
	SUN_YAW_DEG = 1,
	SUN_ENERGY = 2,
	SUN_R = 3,
	SUN_G = 4,
	SUN_B = 5,
	AMBIENT_ENERGY = 6,
	FOG_DENSITY = 7,
	FOG_R = 8,
	FOG_G = 9,
	FOG_B = 10,
	HEADLIGHTS_ON = 11
}

const OUT_BUFFER_SIZE := 12

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func create_output_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(OUT_BUFFER_SIZE)
	buf.fill(0.0)
	return buf

static func wrap_hour(hour_24: float) -> float:
	var safe := sanitize_float(hour_24, 12.0)
	var wrapped := fmod(safe, 24.0)
	if wrapped < 0.0:
		wrapped += 24.0
	return wrapped

static func evaluate_atmosphere(
	out_buf: PackedFloat32Array,
	hour_24: float,
	district_name: String = "Centro"
) -> void:
	if out_buf.size() < OUT_BUFFER_SIZE:
		return
	var h := wrap_hour(hour_24)
	var solar_phase := (h - 6.0) / 12.0 * PI
	var sun_sin := sin(solar_phase)
	var day_factor := clampf(sun_sin, 0.0, 1.0)
	var golden := clampf(1.0 - absf(sun_sin - 0.18) / 0.28, 0.0, 1.0) * float(sun_sin >= -0.08)
	var pitch_deg := clampf(-sun_sin * 68.0, -72.0, 28.0)
	var yaw_deg := -115.0 + (h / 24.0) * 230.0
	var sun_energy := lerpf(0.08, 1.45, pow(day_factor, 0.75))
	var sun_col := _compute_sun_color(day_factor, golden)
	var amb_energy := lerpf(0.24, 0.68, day_factor)
	var fog_density := _district_fog_density(district_name, day_factor)
	var fog_col := _compute_fog_color(district_name, day_factor, golden)
	out_buf[OutIdx.SUN_PITCH_DEG] = pitch_deg
	out_buf[OutIdx.SUN_YAW_DEG] = yaw_deg
	out_buf[OutIdx.SUN_ENERGY] = sun_energy
	out_buf[OutIdx.SUN_R] = sun_col.r
	out_buf[OutIdx.SUN_G] = sun_col.g
	out_buf[OutIdx.SUN_B] = sun_col.b
	out_buf[OutIdx.AMBIENT_ENERGY] = amb_energy
	out_buf[OutIdx.FOG_DENSITY] = fog_density
	out_buf[OutIdx.FOG_R] = fog_col.r
	out_buf[OutIdx.FOG_G] = fog_col.g
	out_buf[OutIdx.FOG_B] = fog_col.b
	out_buf[OutIdx.HEADLIGHTS_ON] = 1.0 if (h < 6.5 or h >= 18.25) else 0.0

static func _compute_sun_color(day_factor: float, golden: float) -> Color:
	var night_c := Color(0.22, 0.30, 0.52, 1.0)
	var noon_c := Color(1.0, 0.96, 0.88, 1.0)
	var gold_c := Color(1.0, 0.64, 0.28, 1.0)
	var base := night_c.lerp(noon_c, day_factor)
	return base.lerp(gold_c, golden * 0.85)

static func _district_fog_density(district_name: String, day_factor: float) -> float:
	var base := 0.0014
	match district_name:
		"Industrial":
			base = 0.0032
		"Puerto":
			base = 0.0024
		"Residencial":
			base = 0.0011
		_:
			base = 0.0016
	return lerpf(base * 1.35, base, day_factor)

static func _compute_fog_color(district_name: String, day_factor: float, golden: float) -> Color:
	var night_fog := Color(0.06, 0.09, 0.16, 1.0)
	var day_fog := Color(0.72, 0.80, 0.88, 1.0)
	if district_name == "Industrial":
		day_fog = Color(0.68, 0.64, 0.58, 1.0)
	elif district_name == "Puerto":
		day_fog = Color(0.66, 0.78, 0.86, 1.0)
	var dusk_fog := Color(0.88, 0.58, 0.36, 1.0)
	return night_fog.lerp(day_fog, day_factor).lerp(dusk_fog, golden * 0.65)
