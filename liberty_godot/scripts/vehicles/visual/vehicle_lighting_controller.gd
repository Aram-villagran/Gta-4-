class_name VehicleLightingController
extends RefCounted

enum LightIdx {
	HEADLIGHT_ENERGY = 0,
	TAILLIGHT_ENERGY = 1,
	SIREN_RED_ENERGY = 2,
	SIREN_BLUE_ENERGY = 3,
	ALLOW_DYNAMIC_LIGHT = 4
}

const LIGHT_BUFFER_SIZE := 5
const DYNAMIC_LIGHT_MAX_DIST_SQ := 2025.0
const STROBE_FREQ_HZ := 4.5

var is_police: bool = false
var siren_active: bool = false
var headlights_enabled: bool = false
var braking: bool = false
var _strobe_phase: float = 0.0

static func create_light_buffer() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(LIGHT_BUFFER_SIZE)
	buf.fill(0.0)
	return buf

func configure_role(police_unit: bool) -> void:
	is_police = police_unit
	if not is_police:
		siren_active = false

func step_lights(
	out_buf: PackedFloat32Array,
	delta: float,
	dist_sq_to_camera: float
) -> void:
	if out_buf.size() < LIGHT_BUFFER_SIZE:
		return
	var dt := clampf(MexicanAtmosphereSolver.sanitize_float(delta, 0.016), 0.0, 0.25)
	var d2 := maxf(0.0, MexicanAtmosphereSolver.sanitize_float(dist_sq_to_camera, 0.0))
	var near_cam := 1.0 if d2 <= DYNAMIC_LIGHT_MAX_DIST_SQ else 0.0
	var head_e := 2.4 if headlights_enabled else 0.0
	var tail_e := 2.8 if braking else (0.75 if headlights_enabled else 0.0)
	var red_e := 0.0
	var blue_e := 0.0
	if is_police and siren_active:
		_strobe_phase = fmod(_strobe_phase + dt * STROBE_FREQ_HZ, 1.0)
		var pulse := 0.55 + 0.45 * sin(_strobe_phase * TAU * 2.0)
		if _strobe_phase < 0.5:
			red_e = 3.4 * pulse
		else:
			blue_e = 3.4 * pulse
	out_buf[LightIdx.HEADLIGHT_ENERGY] = head_e
	out_buf[LightIdx.TAILLIGHT_ENERGY] = tail_e
	out_buf[LightIdx.SIREN_RED_ENERGY] = red_e
	out_buf[LightIdx.SIREN_BLUE_ENERGY] = blue_e
	out_buf[LightIdx.ALLOW_DYNAMIC_LIGHT] = near_cam
