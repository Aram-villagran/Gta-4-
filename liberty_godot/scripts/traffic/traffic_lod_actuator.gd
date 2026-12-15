class_name TrafficLodActuator
extends RefCounted

## Applies deterministic LOD tier throttling to traffic vehicle nodes (P3.5).
## Reduces physics/render overhead for distant vehicles while keeping FULL tier
## at 60 Hz without modifying traffic_vehicle.gd internals.

const INTERVAL_STEP_MOD: int = 4
const DATA_STEP_MOD: int = 12
const META_LOD_TIER: StringName = &"liberty_lod_tier"

var _stepped_this_tick: int = 0
var _throttled_this_tick: int = 0


func begin_tick() -> void:
	_stepped_this_tick = 0
	_throttled_this_tick = 0


func should_step_tier(tier: int, tick_index: int, slot_index: int) -> bool:
	if tier <= TrafficLodTierSolver.Tier.SIMPLIFIED:
		return true
	if tier == TrafficLodTierSolver.Tier.INTERVAL:
		return ((tick_index + slot_index) % INTERVAL_STEP_MOD) == 0
	return ((tick_index + slot_index) % DATA_STEP_MOD) == 0


func apply_to_vehicle(
	vehicle: Node3D,
	tier: int,
	tick_index: int,
	slot_index: int
) -> bool:
	if not NodeHealthGuard.is_alive(vehicle):
		return false
	var step_now: bool = should_step_tier(tier, tick_index, slot_index)
	vehicle.set_meta(META_LOD_TIER, tier)
	vehicle.set_physics_process(step_now)
	var should_render: bool = tier < TrafficLodTierSolver.Tier.DATA
	if vehicle.visible != should_render:
		vehicle.visible = should_render
	if step_now:
		_stepped_this_tick += 1
	else:
		_throttled_this_tick += 1
	return step_now


func get_stepped_count() -> int:
	return _stepped_this_tick


func get_throttled_count() -> int:
	return _throttled_this_tick
