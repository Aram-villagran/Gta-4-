class_name MolotovTickGuard
extends RefCounted

## Deduplicates multi-collider fire contacts on the same target within the same
## physics tick or cooldown window (Anexo B #4).

const MAX_TRACKED_TARGETS: int = 128

var _min_tick_gap: int = 1
var _last_hit_tick: Dictionary = {}


func _init(min_tick_gap: int = 1) -> void:
	_min_tick_gap = maxi(1, min_tick_gap)


func try_register_hit(target: Node, current_tick: int = -1) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var tick: int = current_tick if current_tick >= 0 else Engine.get_physics_frames()
	var id: int = target.get_instance_id()
	if _last_hit_tick.has(id):
		var prev_tick: int = int(_last_hit_tick[id])
		if (tick - prev_tick) < _min_tick_gap:
			return false
	if _last_hit_tick.size() >= MAX_TRACKED_TARGETS:
		_prune_stale_entries(tick)
	_last_hit_tick[id] = tick
	return true


func reset() -> void:
	_last_hit_tick.clear()


func tracked_count() -> int:
	return _last_hit_tick.size()


func _prune_stale_entries(current_tick: int) -> void:
	var stale_ids: Array[int] = []
	for key: Variant in _last_hit_tick.keys():
		var id: int = int(key)
		var prev_tick: int = int(_last_hit_tick[id])
		if not is_instance_id_valid(id) or (current_tick - prev_tick) >= _min_tick_gap:
			stale_ids.append(id)
	for id: int in stale_ids:
		_last_hit_tick.erase(id)
