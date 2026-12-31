class_name Slice12HardeningChecks
extends Node

## Deterministic verification suite (16 checks) for Slice 12 hardening:
## 1) Real VehicleHealth._explode() chain blast across two real sedans
## 2) MolotovTickGuard (Anexo B #4)
## 3) WitnessCallState (Anexo B #6)
## 4) NodeHealthGuard (Audit Eje I #I2)

const SEDAN_PATH := "res://scenes/vehicle/sedan.tscn"

var _tree: SceneTree = null
var _district: Node = null
var _check_cb: Callable = Callable()
var _started: bool = false
var _done: bool = false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check_cb = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check_cb.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	await _check_real_chain_explosion(_tree, _district, _check_cb)
	run_with_check(_check_cb)
	_done = true


static func run_with_check(check_fn: Callable) -> void:
	_check_molotov_guard(check_fn)
	_check_witness_state(check_fn)
	_check_node_health_guard(check_fn)


static func _check_real_chain_explosion(
	tree: SceneTree, district: Node, check_fn: Callable
) -> void:
	var packed: PackedScene = load(SEDAN_PATH)
	if packed == null or tree == null or district == null:
		check_fn.call(false, "ChainBlast: carga sedan.tscn para prueba real")
		return
	var sedan_a: RigidBody3D = packed.instantiate() as RigidBody3D
	var sedan_b: RigidBody3D = packed.instantiate() as RigidBody3D
	sedan_a.freeze = true
	sedan_b.freeze = true
	district.add_child(sedan_a)
	district.add_child(sedan_b)
	sedan_a.global_position = Vector3(120.0, 1.0, 120.0)
	sedan_b.global_position = Vector3(124.5, 1.0, 120.0)
	await tree.physics_frame
	await tree.physics_frame
	_check_chain_damage(sedan_a, sedan_b, check_fn)
	sedan_a.queue_free()
	sedan_b.queue_free()


static func _check_chain_damage(sedan_a: Node, sedan_b: Node, check_fn: Callable) -> void:
	var health_a: Node = sedan_a.get_node_or_null("VehicleHealth")
	var health_b: Node = sedan_b.get_node_or_null("VehicleHealth")
	var initial_b: float = float(health_b.get("health")) if health_b != null else 0.0
	if health_a != null:
		health_a.call("_explode")
	check_fn.call(
		health_a != null and bool(health_a.get("_exploded")) and sedan_a.is_in_group("wrecks"),
		"ChainBlast: real VehicleHealth._explode() converts source sedan to wreck"
	)
	check_fn.call(
		health_a != null and is_equal_approx(float(health_a.get("health")), float(health_a.get("max_health"))),
		"ChainBlast: real blast causes zero self-damage on source sedan"
	)
	var after_b: float = float(health_b.get("health")) if health_b != null else initial_b
	check_fn.call(
		health_b != null and after_b < initial_b,
		"ChainBlast: real sedan at 4.5m receives effective chain damage (%.1f -> %.1f)" % [initial_b, after_b]
	)
	check_fn.call(
		health_b != null and after_b > 0.0 and not bool(health_b.get("_exploded")),
		"ChainBlast: chain damage attenuates with distance without instant overkill"
	)


static func _check_molotov_guard(check_fn: Callable) -> void:
	var guard: MolotovTickGuard = MolotovTickGuard.new(2)
	var ped_a: Node = Node.new()
	var ped_b: Node = Node.new()
	check_fn.call(guard.try_register_hit(ped_a, 100), "MolotovGuard: first collider hit at tick 100 allowed")
	check_fn.call(not guard.try_register_hit(ped_a, 100), "MolotovGuard: duplicate collider same tick blocked")
	check_fn.call(guard.try_register_hit(ped_b, 100), "MolotovGuard: independent target allowed same tick")
	check_fn.call(guard.try_register_hit(ped_a, 102), "MolotovGuard: target allowed again after tick gap")
	ped_a.free()
	ped_b.free()


static func _check_witness_state(check_fn: Callable) -> void:
	var state: WitnessCallState = WitnessCallState.new()
	var triggered: bool = state.accumulate_crime(Vector3(10.0, 0.0, 20.0), 1.0, 1.0)
	check_fn.call(triggered and state.has_pending_call(), "WitnessState: triggers pending call at threshold")
	var failed_pos: Vector3 = state.finalize_dispatch(false, 15.0)
	check_fn.call(
		failed_pos == Vector3.ZERO and is_equal_approx(state.get_load(), 0.0) and not state.has_pending_call(),
		"WitnessState: failed dispatch clears load and position (no ghost call)"
	)
	state.accumulate_crime(Vector3(90.0, 0.0, -40.0), 1.0, 1.0)
	var ok_pos: Vector3 = state.finalize_dispatch(true, 10.0)
	check_fn.call(ok_pos == Vector3(90.0, 0.0, -40.0), "WitnessState: new report uses fresh position only")
	check_fn.call(not state.can_report(), "WitnessState: cooldown active after successful dispatch")


static func _check_node_health_guard(check_fn: Callable) -> void:
	var alive_node: Node = Node.new()
	var doomed_node: Node = Node.new()
	check_fn.call(NodeHealthGuard.is_alive(alive_node), "NodeGuard: active node is alive")
	check_fn.call(not NodeHealthGuard.is_alive(null), "NodeGuard: null node is not alive")
	doomed_node.queue_free()
	check_fn.call(not NodeHealthGuard.is_alive(doomed_node), "NodeGuard: queued_for_deletion node is not alive")
	var list: Array = [alive_node, doomed_node, null]
	var removed: int = NodeHealthGuard.prune_dead_nodes(list)
	check_fn.call(removed == 2 and list.size() == 1 and list[0] == alive_node, "NodeGuard: compacts dead entries in-place")
	alive_node.free()
	doomed_node.free()
