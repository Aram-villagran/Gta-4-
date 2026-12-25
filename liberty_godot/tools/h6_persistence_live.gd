extends Node
## Hito 6: guardado por ranuras en la partida viva. Cobros, cama y garaje reales
## escriben en una carpeta de prueba y se comprueba lo que vuelve al cargar.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const TEST_DIR := "user://test_h6_live"
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _player: CharacterBody3D = null
var _slots: SaveSlotManager = null
var _house: Node3D = null
var _bed: Node3D = null
var _money: Node = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H6P] Guardado en tres ranuras, cama y garaje")
	var failures := H6PersistenceChecks.run_all()
	_check.call(failures.is_empty(), "formato, firma y rescate del guardado %s" % [failures])
	_player = _tree.get_first_node_in_group(&"player")
	while _player.is_boarding() or _player.is_dead():
		await _tree.physics_frame
	_slots = _tree.get_first_node_in_group(&"save_slots")
	_house = _tree.get_first_node_in_group(&"safehouse")
	_money = _tree.root.get_node(^"GlobalMoney")
	_check.call(_slots != null and _slots.name == &"SaveSlotManager", "el mundo trae el gestor de ranuras")
	if _slots != null and _house != null:
		_bed = _house.get_node(^"Bed")
		await _stage()
	_done = true


func _stage() -> void:
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	var before := {"dir": _slots.base_dir, "slot": _slots.active_slot, "bound": _slots.bound,
		"done": _slots.contracts_done, "money": _money.money}
	var contacts: Node = _slots.get_node(^"../ContactMissions")
	var arcs: Dictionary = contacts.capture_state()
	_slots.base_dir = TEST_DIR
	_wipe()
	_slots.claim_free_slot()
	_player.velocity = Vector3.ZERO
	_tree.root.get_node(^"WantedManager").clear_wanted()
	_payments(contacts)
	_bed_slots()
	_garage(contacts)
	_untouched_when_full()
	_wipe()
	_slots.base_dir = before["dir"]
	_slots.active_slot = before["slot"]
	_slots.bound = before["bound"]
	_slots.contracts_done = before["done"]
	contacts.restore_state(arcs)
	_set_money(before["money"])
	_player._respawn()
	_player.velocity = Vector3.ZERO
	_tree.root.get_node(^"WantedManager").clear_wanted()
	await _tree.physics_frame
	freeze.thaw()


func _payments(contacts: Node) -> void:
	var contracts: Node = _slots.get_node(^"../StreetContracts")
	contracts.director.stops.assign([_player.global_position])
	contracts.director.last_payout = 70
	contracts._pay()
	var saved := _saved(0)
	_check.call(int(saved.get("contracts_done", -1)) == _slots.contracts_done \
		and int(saved.get("cash", -1)) == _money.money, "cobrar un contrato guarda solo, con el dinero ya sumado")
	var id: StringName = contacts.contacts.keys()[0]
	contacts.reputation[id] = 0
	contacts.active = id
	contacts.mission = {"pay": 90, "title": "Prueba"}
	contacts._player = _player
	contacts._pay()
	var arc: Dictionary = _saved(0).get("contact_arcs", {}).get(String(id), {})
	_check.call(int(arc.get("reputation", -1)) == int(contacts.reputation[id]) \
		and int(arc.get("stage", -1)) == 1, "cumplir un encargo guarda el avance del contacto")


func _bed_slots() -> void:
	_player.global_position = _bed.global_position + Vector3(0.6, 0.9, 0.0)
	_check.call(_bed.get_prompt(_player).contains("ranura 1"), "la cama dice en qué ranura guarda")
	var text: String = _bed.next_slot()
	_check.call(text.contains("Ranura 2: vacía") and _slots.active_slot == 0,
		"F5 enseña la ranura siguiente sin cambiar la de la partida")
	_set_money(4321)
	_bed.interact(_player)
	_check.call(int(_saved(1).get("cash", -1)) == 4321 and int(_saved(0).get("cash", -1)) != 4321,
		"dormir guarda en la ranura elegida y respeta la otra")
	_check.call(_slots.active_slot == 1, "la partida sigue en la ranura elegida")


func _garage(contacts: Node) -> void:
	var car: VehicleBody3D = load(OWN_SCENE).instantiate()
	_house.get_parent().add_child(car)
	car.global_position = _house.garage_position()
	_house.release_vehicle()
	for other in _tree.get_nodes_in_group(&"player_vehicle"):
		other.remove_from_group(&"player_vehicle")
	car.add_to_group(&"player_vehicle")
	_house.enter(_player)
	var fleet: Array = _saved(1).get("garage_fleet", [])
	_check.call(fleet.size() == 1 and int(fleet[0]["archetype"]) == 5, "guardar el sedán propio lo anota en la ranura")
	var at := _player.global_position
	var id: StringName = contacts.contacts.keys()[0]
	var points: int = contacts.reputation[id]
	_house.release_vehicle()
	contacts.reputation[id] = 0
	_set_money(5)
	_player.health = 20.0
	_player.global_position = at + Vector3(3.0, 0.0, 0.0)
	var text: String = _bed.load_chosen()
	_check.call(text.contains("cargada") and _player.global_position.distance_to(at) < 0.05 \
		and _money.money == 4321 and _player.health > 99.0, "cargar repone posición, dinero y salud")
	_check.call(int(contacts.reputation[id]) == points, "cargar repone el avance de los contactos")
	var parked = _house.stored_vehicle()
	_check.call(parked != null and parked.scene_file_path == OWN_SCENE and parked.freeze,
		"cargar devuelve el sedán al garaje")
	_street_car()
	_house.release_vehicle()
	car.queue_free()


## Un coche de calle vuelve con su clase, su pintura, su motor y su daño.
func _street_car() -> void:
	var fleet := load("res://scripts/world/save_garage_fleet.gd")
	var item := {"archetype": 1, "color_idx": 2, "armor_level": 1, "engine_level": 1, "hp_ratio": 0.5}
	fleet.restore(_house, [item])
	var back: Array = fleet.capture(_house)
	var same := back.size() == 1
	for key: String in item:
		same = same and is_equal_approx(float(back[0][key]), float(item[key]))
	_check.call(same, "un coche de calle conserva clase, pintura, mejoras y daño %s" % [back])
	var street = _house.stored_vehicle()
	fleet.restore(_house, [])
	_check.call(street != null and street.is_queued_for_deletion(), "cargar un garaje vacío no deja el coche anterior")


func _untouched_when_full() -> void:
	var snapshot := _saved(1)
	_slots.save_slot(2, snapshot)
	_slots.claim_free_slot()
	_set_money(77)
	_house.enter(_player)
	_bed.interact(_player)
	var kept := true
	for slot in 3:
		kept = kept and int(_saved(slot).get("cash", 77)) != 77
	_check.call(not _slots.bound and kept, "con las tres ranuras ocupadas nada se pisa sin elegir")


## Lee una ranura sin cambiar la de la partida.
func _saved(slot: int) -> Dictionary:
	var active := _slots.active_slot
	var bound := _slots.bound
	var loaded := _slots.load_slot(slot)
	_slots.active_slot = active
	_slots.bound = bound
	return loaded["payload"] if loaded["ok"] else {}


func _set_money(amount: int) -> void:
	_money.add(amount - _money.money)
	_money.spend(_money.money - amount)


func _wipe() -> void:
	for slot in 3:
		_slots.delete_slot(slot)
