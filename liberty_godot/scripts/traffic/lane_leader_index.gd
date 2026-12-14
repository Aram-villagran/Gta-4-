class_name LaneLeaderIndex
extends RefCounted

## Preallocated O(N log N) spatial index per traffic lane.
## Eliminates O(N^2) fleet scans when resolving each vehicle's forward leader.

const INVALID_INDEX: int = -1

var _capacity: int = 0
var _count: int = 0
var _lane_ids: PackedInt32Array = PackedInt32Array()
var _progress_s: PackedFloat32Array = PackedFloat32Array()
var _sorted_order: PackedInt32Array = PackedInt32Array()
var _leader_slot: PackedInt32Array = PackedInt32Array()
var _leader_gap: PackedFloat32Array = PackedFloat32Array()


func reserve(max_vehicles: int) -> void:
	if max_vehicles <= _capacity:
		return
	_capacity = max_vehicles
	_lane_ids.resize(_capacity)
	_progress_s.resize(_capacity)
	_sorted_order.resize(_capacity)
	_leader_slot.resize(_capacity)
	_leader_gap.resize(_capacity)


func begin_frame(active_count: int) -> void:
	if active_count > _capacity:
		reserve(maxi(active_count, _capacity * 2))
	_count = maxi(0, active_count)
	for i: int in range(_count):
		_sorted_order[i] = i
		_leader_slot[i] = INVALID_INDEX
		_leader_gap[i] = INF


func set_entry(slot: int, lane_id: int, longitudinal_s: float) -> void:
	if slot < 0 or slot >= _count:
		return
	_lane_ids[slot] = lane_id
	_progress_s[slot] = longitudinal_s


func build(lane_wrap_length: float = 0.0) -> void:
	if _count <= 1:
		return
	_insertion_sort_order()
	var run_start: int = 0
	while run_start < _count:
		var lane: int = _lane_ids[_sorted_order[run_start]]
		var run_end: int = run_start + 1
		while run_end < _count and _lane_ids[_sorted_order[run_end]] == lane:
			run_end += 1
		_link_lane_run(run_start, run_end, lane_wrap_length)
		run_start = run_end


func get_leader_slot(slot: int) -> int:
	if slot < 0 or slot >= _count:
		return INVALID_INDEX
	return _leader_slot[slot]


func get_leader_gap(slot: int) -> float:
	if slot < 0 or slot >= _count:
		return INF
	return _leader_gap[slot]


func _insertion_sort_order() -> void:
	for i: int in range(1, _count):
		var key_slot: int = _sorted_order[i]
		var key_lane: int = _lane_ids[key_slot]
		var key_s: float = _progress_s[key_slot]
		var j: int = i - 1
		while j >= 0 and _is_before(key_lane, key_s, _sorted_order[j]):
			_sorted_order[j + 1] = _sorted_order[j]
			j -= 1
		_sorted_order[j + 1] = key_slot


func _is_before(lane_a: int, s_a: float, slot_b: int) -> bool:
	var lane_b: int = _lane_ids[slot_b]
	if lane_a != lane_b:
		return lane_a < lane_b
	return s_a < _progress_s[slot_b]


func _link_lane_run(run_start: int, run_end: int, wrap_length: float) -> void:
	var run_len: int = run_end - run_start
	if run_len <= 1:
		return
	for offset: int in range(run_len - 1):
		var cur_slot: int = _sorted_order[run_start + offset]
		var nxt_slot: int = _sorted_order[run_start + offset + 1]
		_leader_slot[cur_slot] = nxt_slot
		_leader_gap[cur_slot] = maxf(0.0, _progress_s[nxt_slot] - _progress_s[cur_slot])
	if wrap_length > 0.0:
		var last_slot: int = _sorted_order[run_end - 1]
		var first_slot: int = _sorted_order[run_start]
		var wrapped_gap: float = (wrap_length - _progress_s[last_slot]) + _progress_s[first_slot]
		_leader_slot[last_slot] = first_slot
		_leader_gap[last_slot] = maxf(0.0, wrapped_gap)
