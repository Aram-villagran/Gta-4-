extends RefCounted
## [42p] Prueba independiente de la Pool Party SFW del muelle: líneas de los
## scripts, instanciación en el puerto, luces sin sombra, 12 NPCs con rig y
## NpcAppearance, sueño a 250 m y curación de la barra con cooldown.
## Uso: Slice8PoolParty.run(runner), con runner Callable o con check(ok, texto).

const Zone := preload("res://scripts/world/pool_party_zone.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const PATHS: Array[String] = [
	"res://scripts/world/pool_party_layout.gd",
	"res://scripts/world/pool_party_zone.gd",
	"res://tools/slice8_pool_party.gd",
]
const MAX_LINES := 250
const DOCK_MIN_X := 296.0
const DOCK_MAX_X := 330.0
const DOCK_HALF_Z := 40.0
const DECK_Y := 0.4
const PRICE := 20
const HEAL := 25.0
const START_HEALTH := 50.0
const NPCS := 12


class StubPlayer extends Node3D:
	var health := START_HEALTH
	func heal(amount: float) -> void:
		health = clampf(health + amount, 0.0, 100.0)


static func run(runner = null) -> void:
	var check := _checker(runner)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		_report(check, false, "hay SceneTree para instanciar la fiesta")
		return
	for path in PATHS:
		var lines := _line_count(path)
		_report(check, lines > 0 and lines <= MAX_LINES,
			"%s tiene %d líneas (≤ %d)" % [path.get_file(), lines, MAX_LINES])
	var holder := Node3D.new()
	holder.name = "Slice8PoolParty"
	tree.root.add_child(holder)
	var zone = Zone.new()
	holder.add_child(zone)
	_report(check, zone != null, "la Pool Party SFW se instancia")
	if zone == null:
		holder.queue_free()
		return
	_placement_ok(zone, check)
	_lights_ok(zone, check)
	_npcs_ok(zone, check)
	_sleep_ok(zone, check)
	_heal_ok(zone, holder, tree, check)
	holder.queue_free()


static func _placement_ok(zone, check: Callable) -> void:
	var p: Vector3 = zone.global_position
	var dock := p.x >= DOCK_MIN_X and p.x <= DOCK_MAX_X \
		and absf(p.z) <= DOCK_HALF_Z and absf(p.y - DECK_Y) < 0.01
	var harbor: bool = CityConfig.is_harbor(8, 1) and not CityConfig.over_water(p)
	_report(check, dock and harbor,
		"la fiesta se instancia en el muelle (%.1f, %.2f, %.1f)" % [p.x, p.y, p.z])


static func _lights_ok(zone, check: Callable) -> void:
	var lights: Array[Light3D] = []
	_collect_lights(zone, lights)
	var ok := not lights.is_empty()
	for light in lights:
		ok = ok and not light.shadow_enabled
	_report(check, ok, "pool party: %d luces, ninguna con sombra dinámica" % lights.size())


static func _collect_lights(node: Node, out: Array[Light3D]) -> void:
	if node is Light3D:
		out.append(node as Light3D)
	for child in node.get_children():
		_collect_lights(child, out)


static func _npcs_ok(zone, check: Callable) -> void:
	var npcs: Array = zone.ambient_npcs()
	var rigged := npcs.size() == NPCS
	var pooled := rigged
	var capsule := false
	for npc in npcs:
		var visual: Node = npc.get_node_or_null("Visual")
		var model: Node = npc.get_node_or_null("Visual/Model")
		rigged = rigged and visual != null and visual.has_method("has_rig") \
			and bool(visual.call("has_rig")) and model != null
		pooled = pooled and npc.has_meta(&"npc_body")
		if model != null:
			for mesh in model.find_children("*", "MeshInstance3D", true, false):
				if (mesh as MeshInstance3D).mesh is CapsuleMesh:
					capsule = true
	_report(check, rigged and not capsule,
		"pool party: %d NPCs con rig humanoide y sin cápsulas" % npcs.size())
	_report(check, pooled, "pool party: los %d NPCs pasaron por NpcAppearance" % NPCS)


static func _sleep_ok(zone, check: Callable) -> void:
	zone.update_activation(zone.global_position)
	var near: bool = zone.is_awake() and zone.visible
	zone.update_activation(zone.global_position + Vector3(250.0, 0.0, 0.0))
	var far: bool = not zone.is_awake() and not zone.visible
	var frozen := true
	for npc in zone.ambient_npcs():
		frozen = frozen and npc.process_mode == Node.PROCESS_MODE_DISABLED
	zone.update_activation(zone.global_position)
	_report(check, near and far and frozen and zone.is_awake(),
		"la fiesta despierta cerca, duerme a 250 m con los NPCs congelados y vuelve")


static func _heal_ok(zone, holder: Node3D, tree: SceneTree, check: Callable) -> void:
	var bar = zone.bar_stall()
	if bar == null:
		_report(check, false, "la fiesta expone la barra interactiva")
		return
	var player := StubPlayer.new()
	holder.add_child(player)
	player.global_position = bar.global_position
	var money: Node = tree.root.get_node_or_null("GlobalMoney")
	var before := 0
	if money != null:
		before = int(money.get("money"))
		money.set("money", maxi(before, PRICE * 2))
	var prompt: String = bar.get_prompt(player)
	bar.interact(player)
	var healed := is_equal_approx(player.health, START_HEALTH + HEAL)
	var cooled: bool = zone.cooldown_left() > 0.0
	bar.interact(player)
	var blocked := is_equal_approx(player.health, START_HEALTH + HEAL)
	if money != null:
		money.set("money", before)
	_report(check, prompt != "" and healed and cooled and blocked,
		"barra: prompt E, +25 HP ($20) y cooldown escalar bloquea la segunda bebida")
	player.queue_free()


static func _line_count(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	var count := 0
	while not file.eof_reached():
		var line := file.get_line()
		if file.eof_reached() and line.is_empty():
			break
		count += 1
	file.close()
	return count


static func _checker(runner) -> Callable:
	if runner is Callable:
		return runner
	if runner is Object:
		if runner.has_method("check"):
			return Callable(runner, "check")
		if runner.has_method("check_cb"):
			var callback = runner.call("check_cb")
			if callback is Callable:
				return callback
	return Callable()


static func _report(check: Callable, ok: bool, message: String) -> void:
	if check.is_null():
		print(("[OK] " if ok else "[FALLO] ") + message)
	else:
		check.call(ok, message)
