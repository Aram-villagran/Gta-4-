class_name Slice12IntegrationChecks
extends Node

## Deterministic verification suite for Slice 12 helpers:
## 1) GripModifierStack (Anexo B #7)
## 2) LaneLeaderIndex (Eje D O(N log N) leader lookup)
## 3) ProjectileOwnerGuard (Anexo B #5 self-impact protection)
## Adapter slice: the smoke runner passes a _check callable, while run()
## expects a runner node with check(condition, label), hence _Runner below.

var _check_cb: Callable = Callable()
var _started: bool = false
var _done: bool = false


class _Runner extends Node:
	var check_cb: Callable = Callable()

	func check(condition: bool, label: String) -> void:
		check_cb.call(condition, label)


func bind(_tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_check_cb = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check_cb.is_null():
		return
	_started = true
	var runner := _Runner.new()
	runner.check_cb = _check_cb
	Slice12IntegrationChecks.run(runner)
	runner.free()
	_done = true


static func run(runner: Node) -> void:
	_check_grip_modifier_stack(runner)
	_check_lane_leader_index(runner)
	_check_projectile_owner_guard(runner)


static func _check_grip_modifier_stack(runner: Node) -> void:
	var car: Node = Node.new()
	var g0: float = GripModifierStack.ensure_initialized(car, 1.85)
	runner.check(is_equal_approx(g0, 1.85), "GripStack: initial nominal grip 1.85")

	var g_tire: float = GripModifierStack.set_garage_multiplier(car, 1.10)
	runner.check(is_equal_approx(g_tire, 2.035), "GripStack: garage +10% -> 2.035")

	var g_rain: float = GripModifierStack.set_weather_multiplier(car, 0.72)
	runner.check(is_equal_approx(g_rain, 1.4652), "GripStack: rain 0.72x stacks cleanly")

	var g_dry: float = GripModifierStack.set_weather_multiplier(car, 1.00)
	runner.check(is_equal_approx(g_dry, 2.035), "GripStack: dry weather preserves garage +10%")
	car.free()


static func _check_lane_leader_index(runner: Node) -> void:
	var idx: LaneLeaderIndex = LaneLeaderIndex.new()
	idx.reserve(8)
	idx.begin_frame(5)
	idx.set_entry(0, 2, 120.0)
	idx.set_entry(1, 1, 45.0)
	idx.set_entry(2, 2, 80.0)
	idx.set_entry(3, 1, 10.0)
	idx.set_entry(4, 2, 150.0)
	idx.build(0.0)

	runner.check(idx.get_leader_slot(3) == 1, "LaneIndex: lane 1 slot 3 -> leader 1")
	runner.check(is_equal_approx(idx.get_leader_gap(3), 35.0), "LaneIndex: lane 1 gap 35m")
	runner.check(idx.get_leader_slot(1) == LaneLeaderIndex.INVALID_INDEX, "LaneIndex: front clear")
	runner.check(idx.get_leader_slot(2) == 0, "LaneIndex: lane 2 slot 2 -> leader 0")
	runner.check(idx.get_leader_slot(0) == 4, "LaneIndex: lane 2 slot 0 -> leader 4")
	runner.check(is_equal_approx(idx.get_leader_gap(0), 30.0), "LaneIndex: lane 2 gap 30m")

	idx.build(200.0)
	runner.check(idx.get_leader_slot(4) == 2, "LaneIndex: wrapped lane connects last to first")
	runner.check(is_equal_approx(idx.get_leader_gap(4), 130.0), "LaneIndex: wrapped gap 130m")


static func _check_projectile_owner_guard(runner: Node) -> void:
	var shooter: Node = Node.new()
	var truck: Node = Node.new()
	var turret: Node = Node.new()
	var enemy: Node = Node.new()
	truck.add_child(turret)

	runner.check(
		ProjectileOwnerGuard.should_ignore_hit(shooter, shooter, truck, 0.02),
		"OwnerGuard: ignores direct shooter hit"
	)
	runner.check(
		ProjectileOwnerGuard.should_ignore_hit(truck, shooter, truck, 0.02),
		"OwnerGuard: ignores carrier vehicle hit"
	)
	runner.check(
		ProjectileOwnerGuard.should_ignore_hit(turret, shooter, truck, 0.05),
		"OwnerGuard: ignores carrier child node while arming"
	)
	runner.check(
		not ProjectileOwnerGuard.should_ignore_hit(enemy, shooter, truck, 0.05),
		"OwnerGuard: allows valid target hit"
	)
	turret.free()
	truck.free()
	shooter.free()
	enemy.free()
