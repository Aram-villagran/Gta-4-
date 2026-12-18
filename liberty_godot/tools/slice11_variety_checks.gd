extends SceneTree
## Checks de los solvers puros de variedad (edificios, NPCs y props):
## determinismo, distribución por tier de distrito con muestreo de 100 y
## bordes adversariales. Nombres de roles y arquetipos por su enum.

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
	_test_building_tier_distribution()
	_test_npc_tier_distribution()
	_test_prop_edge_cases()
	_test_seed_sensitivity()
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

func _test_building_tier_distribution() -> void:
	var warehouse_t0: int = 0
	var res_low_t0: int = 0
	var commercial_mid_t2: int = 0
	var res_high_t2: int = 0
	var civic_t2: int = 0
	var warehouse_t2: int = 0
	for i: int in range(100):
		var arch_t0: int = BuildingVarietySolverScript.solve_archetype(101, i, i * 2, 0)
		if arch_t0 == BuildingVarietySolver.Archetype.INDUSTRIAL_WAREHOUSE:
			warehouse_t0 += 1
		elif arch_t0 == BuildingVarietySolver.Archetype.RESIDENTIAL_LOW:
			res_low_t0 += 1
		var arch_t2: int = BuildingVarietySolverScript.solve_archetype(101, i, i * 2, 2)
		if arch_t2 == BuildingVarietySolver.Archetype.COMMERCIAL_MID:
			commercial_mid_t2 += 1
		elif arch_t2 == BuildingVarietySolver.Archetype.RESIDENTIAL_HIGH:
			res_high_t2 += 1
		elif arch_t2 == BuildingVarietySolver.Archetype.CIVIC_PLAZA:
			civic_t2 += 1
		elif arch_t2 == BuildingVarietySolver.Archetype.INDUSTRIAL_WAREHOUSE:
			warehouse_t2 += 1
	_check(warehouse_t0 + res_low_t0 >= 70, "Tier 0 buildings favour warehouse and residential low (%d/100)" % (warehouse_t0 + res_low_t0))
	_check(warehouse_t0 >= res_low_t0, "Tier 0 warehouse counts at least residential low")
	_check(warehouse_t2 == 0, "Tier 2 never produces industrial warehouse")
	_check(commercial_mid_t2 >= 10 and res_high_t2 >= 10 and civic_t2 >= 10, "Tier 2 produces commercial mid, residential high and civic plaza")
	_check(commercial_mid_t2 + res_high_t2 + civic_t2 == 100, "Tier 2 only produces commercial mid, residential high or civic plaza")

func _test_npc_tier_distribution() -> void:
	var worker_t0: int = 0
	var civilian_t0: int = 0
	var vendor_t0: int = 0
	var commuter_t2: int = 0
	var shopper_t2: int = 0
	for i: int in range(100):
		var role_t0: int = NpcVarietySolverScript.solve_role(77, i, 0)
		if role_t0 == NpcVarietySolver.Role.WORKER:
			worker_t0 += 1
		elif role_t0 == NpcVarietySolver.Role.CIVILIAN:
			civilian_t0 += 1
		elif role_t0 == NpcVarietySolver.Role.VENDOR:
			vendor_t0 += 1
		var role_t2: int = NpcVarietySolverScript.solve_role(77, i, 2)
		if role_t2 == NpcVarietySolver.Role.COMMUTER:
			commuter_t2 += 1
		elif role_t2 == NpcVarietySolver.Role.SHOPPER:
			shopper_t2 += 1
	_check(worker_t0 >= 45, "Tier 0 NPCs favour worker (%d/100)" % worker_t0)
	_check(worker_t0 > civilian_t0 and worker_t0 > vendor_t0, "Tier 0 worker is the most frequent role")
	_check(commuter_t2 + shopper_t2 >= 65, "Tier 2 NPCs favour commuter and shopper (%d/100)" % (commuter_t2 + shopper_t2))
	_check(commuter_t2 >= 20 and shopper_t2 >= 20, "Tier 2 produces commuters and shoppers")

func _test_prop_edge_cases() -> void:
	_check(PropDensitySolverScript.solve_density_budget(0, 0.0) == 1, "Density budget with area 0.0 is the minimum 1 at tier 0")
	_check(PropDensitySolverScript.solve_density_budget(1, 0.0) == 1, "Density budget with area 0.0 is the minimum 1 at tier 1")
	_check(PropDensitySolverScript.solve_density_budget(2, 0.0) == 1, "Density budget with area 0.0 is the minimum 1 at tier 2")
	_check(PropDensitySolverScript.solve_density_budget(2, -50.0) == 1, "Density budget with negative area is the minimum 1")
	_check(PropDensitySolverScript.solve_density_budget(-5, 400.0) == PropDensitySolverScript.solve_density_budget(0, 400.0), "District tier -5 behaves as tier 0 in density budget")
	_check(PropDensitySolverScript.solve_density_budget(99, 400.0) == PropDensitySolverScript.solve_density_budget(2, 400.0), "District tier 99 behaves as tier 2 in density budget")
	_check(PropDensitySolverScript.solve_prop_kind(9, 5, 2, -5) == PropDensitySolverScript.solve_prop_kind(9, 5, 2, 0), "Prop kind with tier -5 behaves as tier 0")
	_check(PropDensitySolverScript.solve_prop_kind(9, 5, 2, 99) == PropDensitySolverScript.solve_prop_kind(9, 5, 2, 2), "Prop kind with tier 99 behaves as tier 2")
	var negative_seed_ok: bool = true
	for block: int in range(20):
		var kind_negative: int = PropDensitySolverScript.solve_prop_kind(-999, block, 1, 1)
		if kind_negative < 0 or kind_negative >= PropDensitySolverScript.PROP_KIND_COUNT:
			negative_seed_ok = false
	_check(negative_seed_ok, "Negative seed yields valid prop kind indices")

func _test_seed_sensitivity() -> void:
	var building_differs: bool = false
	var role_differs: bool = false
	var prop_differs: bool = false
	for i: int in range(50):
		var arch_a: int = BuildingVarietySolverScript.solve_archetype(101, i, i * 2, 1)
		var arch_b: int = BuildingVarietySolverScript.solve_archetype(202, i, i * 2, 1)
		if arch_a != arch_b:
			building_differs = true
		var role_a: int = NpcVarietySolverScript.solve_role(77, i, 1)
		var role_b: int = NpcVarietySolverScript.solve_role(778, i, 1)
		if role_a != role_b:
			role_differs = true
		var kind_a: int = PropDensitySolverScript.solve_prop_kind(9, i, 1, 1)
		var kind_b: int = PropDensitySolverScript.solve_prop_kind(99, i, 1, 1)
		if kind_a != kind_b:
			prop_differs = true
	_check(building_differs, "Changing the building seed changes the archetype sequence")
	_check(role_differs, "Changing the NPC seed changes the role sequence")
	_check(prop_differs, "Changing the prop seed changes the prop kind sequence")
