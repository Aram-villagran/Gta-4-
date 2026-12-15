class_name SoakLeakProbe
extends RefCounted

## Tracks object/node counts and static memory across soak windows to detect
## unbounded node leaks or orphan growth (Audit Eje C #C5).

var _baseline_nodes: int = 0
var _baseline_objects: int = 0
var _baseline_memory_bytes: int = 0


func capture_baseline() -> void:
	_baseline_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_baseline_objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_baseline_memory_bytes = int(OS.get_static_memory_usage())


func evaluate_delta(max_allowed_node_growth: int = 16) -> Dictionary:
	var cur_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var cur_objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var cur_mem: int = int(OS.get_static_memory_usage())
	var node_delta: int = cur_nodes - _baseline_nodes
	var obj_delta: int = cur_objects - _baseline_objects
	var mem_delta: int = cur_mem - _baseline_memory_bytes
	return {
		"node_delta": node_delta,
		"object_delta": obj_delta,
		"memory_delta_bytes": mem_delta,
		"within_budget": node_delta <= max_allowed_node_growth,
	}
