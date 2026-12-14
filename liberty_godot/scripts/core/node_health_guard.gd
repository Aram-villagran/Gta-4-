class_name NodeHealthGuard
extends RefCounted

## Safe lifecycle helpers to prevent freed-node dereferences and stale arrays
## across gameplay systems (Audit Eje I #I2).


static func is_alive(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	return not node.is_queued_for_deletion()


static func is_alive_in_tree(node: Node) -> bool:
	if not is_alive(node):
		return false
	return node.is_inside_tree()


static func safe_queue_free(node: Node) -> bool:
	if not is_alive(node):
		return false
	node.queue_free()
	return true


static func prune_dead_nodes(nodes: Array) -> int:
	var write_idx: int = 0
	var removed: int = 0
	var total: int = nodes.size()
	for read_idx: int in range(total):
		var item: Variant = nodes[read_idx]
		if item is Node and is_alive(item as Node):
			if write_idx != read_idx:
				nodes[write_idx] = item
			write_idx += 1
		else:
			removed += 1
	if removed > 0:
		nodes.resize(write_idx)
	return removed
