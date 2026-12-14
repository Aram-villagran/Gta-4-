class_name Slice12HardeningChecks
extends Node

## Deterministic verification suite (16 checks) for Slice 12 hardening helpers:
## 1) VehicleChainExplosion (Anexo B #1)
## 2) MolotovTickGuard (Anexo B #4)
## 3) WitnessCallState (Anexo B #6)
## 4) NodeHealthGuard (Audit Eje I #I2)
## Adapter slice: advance() runs the suite with the smoke check callable.

var _check_cb: Callable = Callable()
var _started: bool = false
var _done: bool = false


func bind(_tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_check_cb = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check_cb.is_null():
		return
	_started = true
	Slice12HardeningChecks.run_with_check(_check_cb)
	_done = true


class _DummyVehicle:
	extends Node3D
	var received_damage: float = 0.0

	func take_damage(amount: float) -> void:
		received_damage += amount


static func run_with_check(check_fn: Callable) -> void:
	_check_chain_explosion(check_fn)
	_check_molotov_guard(check_fn)
	_check_witness_state(check_fn)
	_check_node_health_guard(check_fn)


static func _check_chain_explosion(check_fn: Callable) -> void:
	var src: _DummyVehicle = _DummyVehicle.new()
	var near_car: _DummyVehicle = _DummyVehicle.new()
	var far_car: _DummyVehicle = _DummyVehicle.new()
	src.position = Vector3.ZERO
	near_car.position = Vector3(5.0, 0.0, 0.0)
	far_car.position = Vector3(25.0, 0.0, 0.0)

	var candidates: Array = [src, near_car, far_car]
	var hit_count: int = VehicleChainExplosion.apply_chain_blast(src, candidates, 10.0, 100.0)
	check_fn.call(hit_count == 1, "ChainBlast: hits only 1 vehicle within 10m radius")
	check_fn.call(is_equal_approx(src.received_damage, 0.0), "ChainBlast: zero self-damage")
	check_fn.call(is_equal_approx(near_car.received_damage, 25.0), "ChainBlast: quadratic falloff 25 dmg at 5m")
	check_fn.call(is_equal_approx(far_car.received_damage, 0.0), "ChainBlast: zero damage outside radius")
	src.free()
	near_car.free()
	far_car.free()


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
