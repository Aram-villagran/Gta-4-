extends RefCounted
## [42u] Prueba independiente de las tres plazas urbanas de la Rebanada 8:
## tamaño de los scripts, instanciación, luces sin sombra, NPCs con rig (sin
## cápsulas), sueño a más de 80 m y curación del puesto de snacks.
## Uso: Slice8UrbanPlazas.run(runner), donde runner puede ser un Callable o un
## objeto con check(ok, texto).

const Market := preload("res://scripts/world/urban_market_plaza.gd")
const Fountain := preload("res://scripts/world/urban_fountain_plaza.gd")
const Checkpoint := preload("res://scripts/world/urban_checkpoint_plaza.gd")
const PATHS: Array[String] = [
	"res://scripts/world/urban_market_plaza.gd",
	"res://scripts/world/urban_fountain_plaza.gd",
	"res://scripts/world/urban_checkpoint_plaza.gd",
]
const MAX_LINES := 250
const PRICE := 15
const HEAL := 20.0
const START_HEALTH := 50.0


class StubPlayer extends Node3D:
	var health := START_HEALTH
	func heal(amount: float) -> void:
		health = clampf(health + amount, 0.0, 100.0)


static func run(runner = null) -> void:
	var check := _checker(runner)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		_report(check, false, "hay SceneTree para instanciar las plazas")
		return
	var holder := Node3D.new()
	holder.name = "Slice8UrbanPlazas"
	tree.root.add_child(holder)
	for path in PATHS:
		var lines := _line_count(path)
		_report(check, lines > 0 and lines <= MAX_LINES,
			"%s tiene %d líneas (≤ %d)" % [path.get_file(), lines, MAX_LINES])
	var market := _spawn(holder, Market)
	var fountain := _spawn(holder, Fountain)
	var checkpoint := _spawn(holder, Checkpoint)
	var plazas := [market, fountain, checkpoint]
	var names := ["mercado", "fuente", "puesto"]
	for i in plazas.size():
		var plaza = plazas[i]
		_report(check, plaza != null, "la plaza del %s se instancia" % names[i])
		if plaza == null:
			continue
		_lights_ok(plaza, check, names[i])
		_npcs_ok(plaza, check, names[i])
		_sleep_ok(plaza, check, names[i])
	_heal_ok(market, holder, tree, check)
	holder.queue_free()


static func _spawn(holder: Node3D, script: Script) -> Node3D:
	var plaza = script.new()
	holder.add_child(plaza)
	return plaza as Node3D


static func _lights_ok(plaza: Node3D, check: Callable, label: String) -> void:
	var lights: Array[Light3D] = []
	_collect_lights(plaza, lights)
	var ok := not lights.is_empty()
	for light in lights:
		ok = ok and not light.shadow_enabled
	_report(check, ok, "%s: %d luces, ninguna con sombra dinámica" % [label, lights.size()])


static func _collect_lights(node: Node, out: Array[Light3D]) -> void:
	if node is Light3D:
		out.append(node as Light3D)
	for child in node.get_children():
		_collect_lights(child, out)


static func _npcs_ok(plaza: Node3D, check: Callable, label: String) -> void:
	var npcs: Array = plaza.ambient_npcs()
	var rigged := not npcs.is_empty()
	var pooled := true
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
		"%s: %d NPCs con rig humanoide y sin cápsulas" % [label, npcs.size()])
	_report(check, pooled, "%s: todos los NPCs pasaron por npc_appearance" % label)


static func _sleep_ok(plaza: Node3D, check: Callable, label: String) -> void:
	plaza.update_activation(plaza.global_position)
	var near: bool = plaza.is_awake() and plaza.visible
	plaza.update_activation(plaza.global_position + Vector3(200.0, 0.0, 0.0))
	var far: bool = not plaza.is_awake() and not plaza.visible
	var frozen := true
	for npc in plaza.ambient_npcs():
		frozen = frozen and npc.process_mode == Node.PROCESS_MODE_DISABLED
	plaza.update_activation(plaza.global_position)
	_report(check, near and far and frozen and plaza.is_awake(),
		"%s: despierta cerca, duerme a 200 m y vuelve sin dejar NPCs activos" % label)


static func _heal_ok(market, holder: Node3D, tree: SceneTree, check: Callable) -> void:
	if market == null:
		return
	var stall = market.snack_stall()
	if stall == null:
		_report(check, false, "el mercado expone su puesto de snacks")
		return
	var player := StubPlayer.new()
	holder.add_child(player)
	player.global_position = stall.global_position
	var money: Node = tree.root.get_node_or_null("GlobalMoney")
	var before := 0
	if money != null:
		before = int(money.get("money"))
		money.set("money", maxi(before, PRICE))
	var prompt: String = stall.get_prompt(player)
	stall.interact(player)
	var healed := is_equal_approx(player.health, START_HEALTH + HEAL)
	var cooled: bool = market.cooldown_left() > 0.0
	stall.interact(player)
	var blocked := is_equal_approx(player.health, START_HEALTH + HEAL)
	if money != null:
		money.set("money", before)
	_report(check, prompt != "" and healed and cooled and blocked,
		"puesto de snacks: prompt E, +20 HP ($15) y cooldown bloquea la segunda compra")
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
