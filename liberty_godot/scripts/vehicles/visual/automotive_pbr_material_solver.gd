class_name AutomotivePbrMaterialSolver
extends RefCounted

enum FinishPreset {
	GLOSS_FACTORY = 0,
	METALLIC_SHOWROOM = 1,
	WORK_FLEET = 2,
	POLICE_PATROL = 3,
	AGED_STREET = 4
}

enum ParamIdx {
	METALLIC = 0,
	ROUGHNESS = 1,
	CLEARCOAT = 2,
	CLEARCOAT_ROUGHNESS = 3,
	FLAKE_STRENGTH = 4,
	DIRT_TARGET = 5
}

const PARAM_BUFFER_SIZE := 6
const MAX_SAFE_FLAKE_STRENGTH := 0.09
const SHADER_PATH := "res://shaders/vehicles/liberty_automotive_clearcoat.gdshader"

static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value

static func create_param_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(PARAM_BUFFER_SIZE)
	buf.fill(0.0)
	return buf

static func district_dirt_target(district_name: String) -> float:
	match district_name:
		"Industrial":
			return 0.44
		"Puerto":
			return 0.34
		"Centro":
			return 0.16
		"Residencial":
			return 0.08
		_:
			return 0.18

static func district_dirt_tint(district_name: String) -> Color:
	match district_name:
		"Industrial":
			return Color(0.24, 0.22, 0.20, 1.0)
		"Puerto":
			return Color(0.46, 0.45, 0.42, 1.0)
		_:
			return Color(0.38, 0.32, 0.25, 1.0)

static func evaluate_finish_params(
	out_buf: PackedFloat32Array,
	preset: int,
	district_name: String
) -> void:
	if out_buf.size() < PARAM_BUFFER_SIZE:
		return
	out_buf.fill(0.0)
	var dirt := district_dirt_target(district_name)
	match preset:
		FinishPreset.METALLIC_SHOWROOM:
			_write_params(out_buf, 0.72, 0.22, 0.94, 0.06, 0.075, dirt * 0.75)
		FinishPreset.WORK_FLEET:
			_write_params(out_buf, 0.25, 0.42, 0.55, 0.20, 0.02, minf(0.65, dirt + 0.12))
		FinishPreset.POLICE_PATROL:
			_write_params(out_buf, 0.38, 0.24, 0.90, 0.08, 0.03, dirt * 0.65)
		FinishPreset.AGED_STREET:
			_write_params(out_buf, 0.32, 0.54, 0.32, 0.34, 0.03, minf(0.75, dirt + 0.18))
		_:
			_write_params(out_buf, 0.52, 0.26, 0.88, 0.09, 0.055, dirt)

static func _write_params(
	out_buf: PackedFloat32Array,
	met: float,
	rough: float,
	cc: float,
	cc_rough: float,
	flake: float,
	dirt: float
) -> void:
	out_buf[ParamIdx.METALLIC] = clampf(met, 0.0, 1.0)
	out_buf[ParamIdx.ROUGHNESS] = clampf(rough, 0.04, 1.0)
	out_buf[ParamIdx.CLEARCOAT] = clampf(cc, 0.0, 1.0)
	out_buf[ParamIdx.CLEARCOAT_ROUGHNESS] = clampf(cc_rough, 0.02, 1.0)
	out_buf[ParamIdx.FLAKE_STRENGTH] = clampf(flake, 0.0, MAX_SAFE_FLAKE_STRENGTH)
	out_buf[ParamIdx.DIRT_TARGET] = clampf(dirt, 0.0, 0.90)

static func build_clearcoat_material(
	base_paint: Color,
	preset: int,
	district_name: String = "Centro"
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(SHADER_PATH):
		mat.shader = load(SHADER_PATH)
	var buf := create_param_buffer()
	evaluate_finish_params(buf, preset, district_name)
	var safe_paint := Color(
		clampf(sanitize_float(base_paint.r, 0.5), 0.02, 1.0),
		clampf(sanitize_float(base_paint.g, 0.5), 0.02, 1.0),
		clampf(sanitize_float(base_paint.b, 0.5), 0.02, 1.0),
		1.0
	)
	mat.set_shader_parameter("u_base_color", safe_paint)
	mat.set_shader_parameter("u_metallic", buf[ParamIdx.METALLIC])
	mat.set_shader_parameter("u_roughness", buf[ParamIdx.ROUGHNESS])
	mat.set_shader_parameter("u_clearcoat", buf[ParamIdx.CLEARCOAT])
	mat.set_shader_parameter("u_clearcoat_roughness", buf[ParamIdx.CLEARCOAT_ROUGHNESS])
	mat.set_shader_parameter("u_flake_strength", buf[ParamIdx.FLAKE_STRENGTH])
	return mat
