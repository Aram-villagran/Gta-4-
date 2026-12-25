class_name EngineSubmersionState
extends RefCounted

const INTAKE_MIN_SUBMERSION_M := 0.05
const BASE_FLOOD_RATE_PER_S := 0.65
const THROTTLE_SUCTION_MULT := 1.45
const DRY_DRAIN_RATE_PER_S := 0.12
const HYDROLOCK_THRESHOLD := 1.0
const RECOVERABLE_LIMIT := 0.65
const CABIN_FORCE_EXIT_DEPTH_M := 1.15

var flood_level: float = 0.0
var engine_flooded: bool = false
var intake_height_local: float = 0.42
var intake_z_local: float = -1.65

func configure_for_archetype(archetype_idx: int) -> void:
	match archetype_idx:
		1:
			intake_height_local = 0.68
			intake_z_local = -1.85
		3:
			intake_height_local = 0.34
			intake_z_local = -1.55
		4:
			intake_height_local = 0.74
			intake_z_local = -2.10
		_:
			intake_height_local = 0.42
			intake_z_local = -1.65

func get_intake_world_pos(xform: Transform3D) -> Vector3:
	return xform * Vector3(0.0, intake_height_local, intake_z_local)

func step_submersion(
	xform: Transform3D,
	throttle_input: float,
	delta: float,
	time_s: float,
	shore_x: float
) -> bool:
	var dt := clampf(HarborWaveSolver.sanitize_float(delta, 0.0), 0.0, 0.25)
	if dt <= 0.0:
		return engine_flooded
	var thr := clampf(absf(HarborWaveSolver.sanitize_float(throttle_input, 0.0)), 0.0, 1.0)
	var intake_pos := get_intake_world_pos(xform)
	var sub_depth := HarborWaveSolver.compute_submersion_depth(intake_pos, time_s, shore_x)
	if sub_depth > INTAKE_MIN_SUBMERSION_M:
		var depth_scale := clampf(sub_depth / 0.45, 0.35, 2.5)
		var suction := 1.0 + thr * THROTTLE_SUCTION_MULT
		flood_level = minf(HYDROLOCK_THRESHOLD, flood_level + BASE_FLOOD_RATE_PER_S * depth_scale * suction * dt)
		if flood_level >= HYDROLOCK_THRESHOLD:
			engine_flooded = true
	elif not engine_flooded and flood_level > 0.0 and flood_level < RECOVERABLE_LIMIT:
		flood_level = maxf(0.0, flood_level - DRY_DRAIN_RATE_PER_S * dt)
	return engine_flooded

func get_water_power_multiplier() -> float:
	if engine_flooded:
		return 0.0
	return clampf(1.0 - flood_level * 0.75, 0.2, 1.0)

func should_force_occupant_exit(
	xform: Transform3D,
	time_s: float,
	shore_x: float
) -> bool:
	var cabin_depth := HarborWaveSolver.compute_submersion_depth(xform.origin, time_s, shore_x)
	return cabin_depth >= CABIN_FORCE_EXIT_DEPTH_M

func reset_flood_state() -> void:
	flood_level = 0.0
	engine_flooded = false
