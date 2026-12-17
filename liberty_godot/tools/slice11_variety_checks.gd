extends SceneTree

const BuildingVarietySolverScript := preload("res://scripts/world/building_variety_solver.gd")
const NpcVarietySolverScript := preload("res://scripts/world/npc_variety_solver.gd")
const PropDensitySolverScript := preload("res://scripts/world/prop_density_solver.gd")

var _passed := 0
var _failed := 0

func _check(cond: bool, label: String) -> void:
if cond:
_passed += 1
else:
_failed += 1
printerr("FAIL: " + label)

func _init() -> void:
_test_building_variety()
_test_npc_variety()
_test_prop_density()
print("SLICE11_VARIETY_CHECKS: %d passed, %d failed" % [_passed, _failed])
quit(0 if _failed == 0 else 1)

func _test_building_variety() -> void:
var a1 := BuildingVarietySolverScript.solve_archetype(42, 3, 7, 1)
var a2 := BuildingVarietySolverScript.solve_archetype(42, 3, 7, 1)
_check(a1 == a2, "Building archetype is deterministic")
_check(a1 >= 0 and a1 < BuildingVarietySolverScript.ARCHETYPE_COUNT, "Building archetype in range")
var floors := BuildingVarietySolverScript.solve_floors(42, 3, 7, a1)
_check(floors >= 1 and floors <= 16, "Building floors in valid range")
var seen := {}
for i in range(40):
var arch := BuildingVarietySolverScript.solve_archetype(101, i, i * 2, 2)
seen[arch] = true
_check(seen.size() >= 2, "Building solver produces variety across blocks")

func _test_npc_variety() -> void:
var r1 := NpcVarietySolverScript.solve_role(77, 12, 2)
var r2 := NpcVarietySolverScript.solve_role(77, 12, 2)
_check(r1 == r2, "NPC role is deterministic")
_check(r1 >= 0 and r1 < NpcVarietySolverScript.ROLE_COUNT, "NPC role in range")
var spd := NpcVarietySolverScript.solve_walk_speed(77, 12, r1)
_check(spd >= 0.85 and spd <= 2.0, "NPC walk speed in realistic range")
var outfits := {}
for i in range(30):
outfits[NpcVarietySolverScript.solve_outfit_index(77, i)] = true
_check(outfits.size() >= 4, "NPC outfit solver produces variety")

func _test_prop_density() -> void:
var d_low := PropDensitySolverScript.solve_density_budget(0, 400.0)
var d_high := PropDensitySolverScript.solve_density_budget(2, 400.0)
_check(d_high > d_low, "High-tier district has higher prop density budget")
var d_clamp := PropDensitySolverScript.solve_density_budget(2, 10000.0)
_check(d_clamp == 64, "Prop density budget is clamped to 64")
var k1 := PropDensitySolverScript.solve_prop_kind(9, 5, 2, 1)
var k2 := PropDensitySolverScript.solve_prop_kind(9, 5, 2, 1)
_check(k1 == k2, "Prop kind is deterministic")
_check(k1 >= 0 and k1 < PropDensitySolverScript.PROP_KIND_COUNT, "Prop kind in range")
