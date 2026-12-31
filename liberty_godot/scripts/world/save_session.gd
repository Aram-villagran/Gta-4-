extends RefCounted
## Une el guardado por ranuras con la partida viva: lee jugador, dinero,
## encargos y garaje del árbol, y los repone al cargar. El formato y el disco
## son cosa de WorldPersistenceBridge y SaveSlotManager.
## La hora del día no viaja en el esquema: al cargar sigue la actual.

const ContactSolver := preload("res://scripts/world/contact_arc_solver.gd")
const GarageFleet := preload("res://scripts/world/save_garage_fleet.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const GroundGate := preload("res://scripts/world/ground_gate.gd")
const GROUP := &"save_slots"


static func manager(node: Node) -> SaveSlotManager:
	return node.get_tree().get_first_node_in_group(GROUP) as SaveSlotManager


## Guarda en la ranura de la partida. Sin ranura elegida no escribe nada.
static func autosave(node: Node) -> bool:
	var slots := manager(node)
	if slots == null or not slots.bound:
		return false
	return save_to(node, slots.active_slot)


static func contract_paid(node: Node) -> void:
	var slots := manager(node)
	if slots != null:
		slots.contracts_done += 1
		autosave(node)


static func save_to(node: Node, slot: int) -> bool:
	var slots := manager(node)
	var snapshot := capture(node)
	if slots == null or snapshot.is_empty():
		return false
	var saved := WorldPersistenceBridge.save_live_session(slots, slot, snapshot)
	if not saved:
		push_warning("Guardado fallido en la ranura %d: %s" % [slot + 1, slots.last_error])
	return saved


## Foto de la partida, o {} si el jugador no está o ha muerto.
static func capture(node: Node) -> Dictionary:
	var tree := node.get_tree()
	var player := tree.get_first_node_in_group(&"player") as CharacterBody3D
	if player == null or player.is_dead():
		return {}
	var car := tree.get_first_node_in_group(&"player_vehicle") as VehicleBody3D
	var at := player.global_position
	if car != null:  # a pie, junto a la puerta: el coche puede seguir ahí al cargar
		at = car.to_global(Vector3(2.0 * VehicleAccess.exit_side(car, player), 0.3, 0.0))
	return WorldPersistenceBridge.capture_runtime_snapshot(
		String(CityConfig.neighborhood_at(at)), at, player._visual_yaw,
		player.health, player.armor, GlobalMoney.money, WantedManager.stars,
		manager(node).contracts_done,
		GarageFleet.capture(tree.get_first_node_in_group(&"safehouse")), _arcs(_module(node, "ContactMissions")))


static func load_from(node: Node, slot: int) -> bool:
	var slots := manager(node)
	var tree := node.get_tree()
	var player := tree.get_first_node_in_group(&"player") as CharacterBody3D
	if slots == null or player == null or player.is_dead():
		return false
	var loaded := slots.load_slot(slot)
	if not bool(loaded["ok"]):
		return false
	var data: Dictionary = loaded["payload"]
	var contracts := _module(node, "StreetContracts")
	if contracts != null and contracts.is_busy():
		contracts.abandon()
	var contacts := _module(node, "ContactMissions")
	if contacts != null:
		contacts.restore_state(_reputations(data["contact_arcs"]))
	slots.contracts_done = int(data["contracts_done"])
	GarageFleet.restore(tree.get_first_node_in_group(&"safehouse"), data["garage_fleet"])
	_restore_player(player, data)
	return true


static func _restore_player(player: CharacterBody3D, data: Dictionary) -> void:
	player.velocity = Vector3.ZERO
	var at := WorldPersistenceBridge.extract_player_position(data)
	GroundGate.settle(player.get_tree(), at)
	player.global_position = at
	player.reset_physics_interpolation()
	player._visual_yaw = float(data["player_yaw"])
	player.health = float(data["health"])
	player.armor = float(data["armor"])
	var difference := int(data["cash"]) - GlobalMoney.money
	GlobalMoney.add(difference)
	GlobalMoney.spend(-difference)
	WantedManager.set_stars(int(data["dispatch_code"]))


static func _module(node: Node, module_name: String) -> Node:
	return manager(node).get_parent().get_node_or_null(NodePath(module_name))


static func _arcs(contacts: Node) -> Dictionary:
	var arcs := {}
	if contacts == null:
		return arcs
	var saved: Dictionary = contacts.capture_state()
	for id: String in saved:
		var points := int(saved[id])
		arcs[id] = {"stage": ContactSolver.mission_index(points), "reputation": points,
			"completed": ContactSolver.is_closed(points)}
	return arcs


static func _reputations(arcs: Dictionary) -> Dictionary:
	var out := {}
	for id: String in arcs:
		out[id] = int(arcs[id]["reputation"])
	return out
