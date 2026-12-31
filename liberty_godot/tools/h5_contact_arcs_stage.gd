extends RefCounted
## Escenario común de la prueba en vivo de los contactos: engancha el módulo
## ContactMissions del distrito cargado al hub, el jugador, los coches, el dinero
## y la búsqueda reales, da los pasos de uno en uno y lo deja todo como estaba.

const Solver := preload("res://scripts/world/contact_arc_solver.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const NACHO := &"mecanico"
const LUPE := &"comerciante"
const TONO := &"muelle"
const VALE := &"corredor"
const ERRAND := &"encargo"
const FEET := Vector3(0.0, 0.95, 0.0)
## Cuadros de sobra para la animación de subir al coche o bajar (1,05 s).
const BOARDING := 75

var done := false
var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _traffic := TrafficFreeze.new()
var _steps: Array[Callable] = []
var _resume_at := 0
var _saved := {}
var _player = null
var _money: Node = null
var _wanted: Node = null
var _signals: Node = null
var _hub: Node = null
var _talker: Node = null
var _race = null
var _arcs = null
var _aside: Array[Node] = []


func _init(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	var world: Node = district.get_node("Slice7World")
	_arcs = world.get_node("ContactMissions")
	_hub = world.get_node("InteractHub")
	_talker = world.get_node("NpcInteraction")
	_race = world.get_node("StreetRace")
	_player = tree.get_first_node_in_group("player")
	_money = tree.root.get_node("GlobalMoney")
	_wanted = tree.root.get_node("WantedManager")
	_signals = tree.root.get_node("GlobalSignals")
	_saved = {"at": _player.global_position, "money": _money.money, "stars": _wanted.stars,
		"health": _player.health, "armor": _player.armor, "active": _player.active}
	_traffic.freeze(_tree)
	_wanted.clear_wanted()
	_race.remove_from_group(&"interactables")  # su salida está en la de Nacho
	_talker.remove_from_group(&"interactables")  # un peatón cercano taparía el aviso
	_player.set_physics_process(false)
	_player.active = true
	_steps = _plan()


func _plan() -> Array[Callable]:
	return []


func advance() -> void:
	if done or Engine.get_physics_frames() < _resume_at:
		return
	_steps.pop_front().call()
	if _steps.is_empty():
		_restore()
		done = true


func _restore() -> void:
	_arcs.restore_state({})
	_arcs.view.say(" ")
	_arcs.view.tick(60.0)
	_arcs.perks.tip_ready_ms = 0
	for use: StringName in [ERRAND, &"trabajo", &"prueba"]:
		_arcs.pool.retire(use)
	_race.set_night_override(null)
	for car in _aside:
		if is_instance_valid(car):
			car.add_to_group(&"vehicles")
	_race.add_to_group(&"interactables")
	_talker.add_to_group(&"interactables")
	_player.set_physics_process(true)
	_player.health = _saved["health"]
	_player.armor = _saved["armor"]
	_player.active = _saved["active"]
	_player.global_position = _saved["at"]
	_player.velocity = Vector3.ZERO
	_wanted.set_stars(_saved["stars"])
	_set_money(_saved["money"])
	_traffic.thaw()


# --- Manos del jugador -------------------------------------------------------

func _wait(frames: int) -> void:
	_resume_at = Engine.get_physics_frames() + frames


func _set_money(amount: int) -> void:
	_money.money = amount
	_money.money_changed.emit(amount)


## Aviso del hub junto a un contacto, sin su caché de 100 ms.
func _stand(id: StringName, gap := 1.5) -> String:
	_player.global_position = _arcs.contacts[id].global_position + Vector3(gap, 0.05, 0.0)
	_hub.set("_stamp", -1000)
	return _hub.get_prompt(_player)


## Lo mismo que la tecla E de GameManager junto a un punto de interés.
func _press_e() -> void:
	_hub.set("_stamp", -1000)
	_district.call("_interact")


## Con esa reputación, acepta el encargo que toque con E y 100 $ en el bolsillo.
func _accept(id: StringName, reputation: int) -> void:
	_arcs.restore_state({String(id): reputation})
	_clear_bay(id)
	_set_money(100)
	_stand(id)
	_press_e()


## El tráfico detenido en el carril del prestado deja de contar hasta _restore().
## También los dos corredores de StreetRace, que hoy esperan en la salida de Nacho
## y en el juego la tapan (docs/KNOWN_LIMITATIONS.md).
func _clear_bay(id: StringName) -> void:
	for car in _tree.get_nodes_in_group(&"vehicles"):
		if not car.controlled and car.global_position.distance_to(Solver.CONTACTS[id]["bay"]) < 12.0:
			car.remove_from_group(&"vehicles")
			_aside.append(car)


func _go(at: Vector3) -> void:
	_player.global_position = at + FEET
	_arcs.tick(0.1)


func _go_home(id: StringName) -> void:
	_go(_arcs.pending[0] if _arcs.pending.size() == 1 else Solver.CONTACTS[id]["stand"])


## Sube por la vía del juego a un coche quieto: la animación pide esperar.
func _board(car: VehicleBody3D) -> void:
	car.freeze = true
	_district.call("_enter_vehicle", car)
	_wait(BOARDING)


func _drive(car: VehicleBody3D, at: Vector3) -> void:
	car.global_position = at + Vector3.UP
	car.linear_velocity = Vector3.ZERO
	_go(at)


func _text() -> String:
	return _arcs.view.text()


func _reputation(id: StringName) -> int:
	return _arcs.reputation[id]
