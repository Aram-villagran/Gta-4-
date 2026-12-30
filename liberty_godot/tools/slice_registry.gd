extends RefCounted
## Rebanadas de la prueba funcional en orden de ejecución.
## Las rebanadas nuevas se registran solo aquí.
const LIST := [
	preload("res://tools/slice4_checks.gd"),
	preload("res://tools/slice5_checks.gd"),
	preload("res://tools/slice5_extra.gd"),
	preload("res://tools/slice6_checks.gd"),
	preload("res://tools/slice7_checks.gd"),
	preload("res://tools/slice8_checks.gd"),
	preload("res://tools/slice8b_checks.gd"),
	preload("res://tools/slice9_checks.gd"),
	preload("res://tools/slice9c_checks.gd"),
	preload("res://tools/slice10_checks.gd"),
	preload("res://tools/slice10b_checks.gd"),
	preload("res://tools/slice10c_checks.gd"),
	preload("res://tools/slice10d_checks.gd"),
	preload("res://tools/slice11_checks.gd"),
	preload("res://tools/slice11b_checks.gd"),
	preload("res://tools/slice11c_checks.gd"),
	preload("res://tools/slice11d_checks.gd"),
	preload("res://tools/slice12_checks.gd"),
	preload("res://tools/slice13_checks.gd"),
	preload("res://tools/slice14_checks.gd"),
	preload("res://tools/slice14b_checks.gd"),
	preload("res://tools/slice15_checks.gd"),
	preload("res://scripts/tests/slice16_checks.gd"),
	preload("res://tools/slice8_camera_door_checks.gd"),
	preload("res://tools/slice12_integration_checks.gd"),
	preload("res://tools/slice12_hardening_checks.gd"),
	preload("res://tools/slice12_traffic_scale_checks.gd"),
	preload("res://tools/slice_audit_checks.gd"),
	preload("res://tools/slice12_reliability_checks.gd"),
	preload("res://tools/slice12_anti_flake_checks.gd"),
	preload("res://tools/slice13_traffic_activation_checks.gd"),
	preload("res://tools/slice_foot_curbs_checks.gd"),
	preload("res://tools/vehicle_crash_checks.gd"),
	preload("res://tools/spawn_ejection_checks.gd"),
	preload("res://tools/police_acoustic_checks.gd"),
	preload("res://tools/theft_ped_acoustics_checks.gd"),
	preload("res://tools/third_person_anim_checks.gd"),
	preload("res://tools/hito4_base_checks.gd"),
	preload("res://tools/hito4_arch_checks.gd"),
	preload("res://tools/node_lifecycle_checks.gd"),
	preload("res://tools/streaming_lifecycle_checks.gd"),
	preload("res://tools/hito4_outer_props_checks.gd"),
	preload("res://tools/outer_traffic_light_checks.gd"),
	preload("res://tools/outer_light_queue_checks.gd"),
	preload("res://tools/dispatch_response_checks.gd"),
	preload("res://tools/street_contracts_checks.gd"),
	preload("res://tools/mx_identity_checks.gd"),
	preload("res://tools/mx_yard_checks.gd"),
	preload("res://tools/mx_handling_checks.gd"),
	preload("res://tools/hito4_poi_checks.gd"),
	preload("res://tools/hito4_garage_checks.gd"),
	preload("res://tools/h5_light_waves_checks.gd"),
	preload("res://tools/h5_atmosphere_checks.gd"),
	preload("res://tools/h5_architecture_checks.gd"),
	preload("res://tools/h5_speed_bump_checks.gd"),
	preload("res://tools/h5_npc_life_checks.gd"),
	preload("res://tools/h5_vehicle_details_checks.gd"),
	preload("res://tools/h5_contact_arcs_checks.gd"),
	preload("res://tools/h6_persistence_live.gd"),
	preload("res://tools/h6_deformation_live.gd"),
	preload("res://tools/h6_water_live.gd"),
	preload("res://tools/h6_tactical_cover_live.gd"),
	preload("res://tools/vulkan_playtester_live.gd"),
	preload("res://tools/h7_bezier_live.gd"),
	preload("res://tools/h7_pbr_live.gd"),
	preload("res://tools/h7_atmosphere_foam_live.gd"),
	preload("res://tools/perf_prewarm_live.gd"),
]


## Ejecuta la suite Slice 12 sobre un runner con check(condición, etiqueta).
static func run_slice12_checks(runner: Node) -> void:
	Slice12IntegrationChecks.run(runner)


## Ejecuta la suite de endurecimiento Slice 12 con un callable de chequeo.
static func run_slice12_hardening_checks(check_fn: Callable) -> void:
	Slice12HardeningChecks.run_with_check(check_fn)


## Ejecuta la suite de escala de tráfico Slice 12 con un callable de chequeo.
static func run_slice12_traffic_scale_checks(check_fn: Callable) -> void:
	Slice12TrafficScaleChecks.run_with_check(check_fn)


## Ejecuta la suite de fiabilidad Slice 12 con un callable de chequeo.
static func run_slice12_reliability_checks(check_fn: Callable) -> void:
	Slice12ReliabilityChecks.run_with_check(check_fn)
