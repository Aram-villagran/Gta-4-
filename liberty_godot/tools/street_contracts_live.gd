extends RefCounted
## Contratos en vivo para street_contracts_checks.gd: el módulo StreetContracts
## del distrito cargado, con el hub, el jugador, el dinero y las estrellas reales.
## Deja todo como estaba, porque pueden correr otras rebanadas detrás.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Solver := preload("res://scripts/world/street_contract_solver.gd")
const Encounters := preload("res://scripts/world/dynamic_encounter_solver.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const RUNTIME_PATH := "res://scripts/world/contract_world_runtime.gd"
const HEALTH_PATH := "res://scripts/combat/vehicle_health.gd"
const Kind := Solver.ContractKind
const Meet := Encounters.EncounterKind
const FEET := Vector3(0.0, 0.95, 0.0)
const NEAR := Vector3(0.0, 0.95, 1.4)
const MARKERS := &"map_markers"

var done := false
var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _traffic := TrafficFreeze.new()
var _signals: Node = null
var _money: Node = null
var _wanted: Node = null
var _player = null
var _hub: Node = null
var _npc: Node = null
var _runtime = null
var _meet = null
var _steps: Array[Callable] = []
var _resume_at := 0
var _saved := {}
var _paid := 0


func _init(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func advance() -> void:
	if done or Engine.get_physics_frames() < _resume_at:
		return
	if _runtime == null and not _setup():
		done = true
		return
	_steps.pop_front().call()
	if _steps.is_empty():
		_restore()
		done = true


func _setup() -> bool:
	var world: Node = _district.get_node_or_null("Slice7World")
	_runtime = world.get_node_or_null("StreetContracts") if world != null else null
	if _runtime == null:
		_check.call(false, "contratos: el módulo StreetContracts está montado en el distrito")
		return false
	_signals = _tree.root.get_node("GlobalSignals")
	_money = _tree.root.get_node("GlobalMoney")
	_wanted = _tree.root.get_node("WantedManager")
	_player = _tree.get_first_node_in_group("player")
	_hub = world.get_node("InteractHub")
	_npc = world.get_node("NpcInteraction")
	_meet = _runtime.encounter
	_saved = {"at": _player.global_position, "money": _money.money, "stars": _wanted.stars,
		"active": _player.active}
	_traffic.freeze(_tree)
	_wanted.clear_wanted()
	_npc.remove_from_group(&"interactables")  # un peatón cercano taparía el aviso
	_player.set_physics_process(false)
	_player.active = true
	_runtime.set_physics_process(false)
	_meet.clear()
	_steps = _plan()
	return true


func _plan() -> Array[Callable]:
	return [_boards, _accept, _label_rate, _arrive, _arrived, _abandon, _respawn,
		_vehicle_health, _out_of_tree]


func _restore() -> void:
	_runtime.set_physics_process(true)
	_meet.clear()
	_npc.add_to_group(&"interactables")
	_player.set_physics_process(true)
	_player.active = _saved["active"]
	_player.global_position = _saved["at"]
	_player.velocity = Vector3.ZERO
	_wanted.set_stars(_saved["stars"])
	_money.money = _saved["money"]
	_money.money_changed.emit(_money.money)
	_traffic.thaw()


func _wait(frames: int) -> void:
	_resume_at = Engine.get_physics_frames() + frames


## Aviso del hub para el jugador puesto en `at`, sin la caché de 100 ms.
func _prompt_at(at: Vector3) -> String:
	_player.global_position = at
	_hub.set("_stamp", -1000)
	return _hub.get_prompt(_player)


## Lo mismo que la tecla E del jugador a pie junto a un punto de interés.
func _press_e() -> void:
	_hub.set("_stamp", -1000)
	_district.call("_interact")


## Quiosco 0 con una oferta conocida de la clase pedida.
func _start(kind: int) -> void:
	var board = _runtime.boards[0]
	var stop := Solver.yard_point(Vector2i(5, 4))
	board.offer = {"kind": kind, "district": &"centro", "stops": [stop] as Array[Vector3],
		"par_time_s": 60.0, "base_payout": 1000}
	_prompt_at(board.global_position + NEAR)
	_press_e()


## Quioscos y patios contra los cuerpos fijos que hay de verdad en el mundo.
func _boards() -> void:
	var ready := true
	for i in _runtime.boards.size():
		var board: Node3D = _runtime.boards[i]
		ready = ready and board.is_in_group(&"interactables") and board.is_in_group(MARKERS) \
			and board.get_meta(&"map_color", null) is Color \
			and CityConfig.neighborhood_at(board.global_position) == CityConfig.NEIGHBORHOODS[i]
	_check.call(ready and _runtime.boards.size() == 4,
		"contratos: módulo montado con un quiosco por barrio, aviso y marca en el radar")
	var blocked: Array[String] = []
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			var block := Vector2i(col, row)
			if Solver.is_open_block(block) or block in Solver.BOARD_BLOCKS:
				blocked.append_array(_solids_at(Solver.yard_point(block)))
	_check.call(blocked.is_empty(), "contratos: nada fijo ocupa los puntos de acera %s" % [blocked])


func _solids_at(spot: Vector3) -> Array[String]:
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.0, 4.4)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform.origin = spot + Vector3(0.0, 1.3, 0.0)
	query.collision_mask = 1
	var out: Array[String] = []
	for hit in _runtime.get_world_3d().direct_space_state.intersect_shape(query):
		if hit["collider"] is StaticBody3D and not hit["collider"] in _runtime.boards:
			out.append(str(hit["collider"].get_path()))
	return out


func _accept() -> void:
	var board = _runtime.boards[0]
	var text := _prompt_at(board.global_position + NEAR)
	_check.call(text == board.prompt and text.begins_with("E — ") \
		and _prompt_at(board.global_position + Vector3(6.0, 0.95, 0.0)) != board.prompt,
		"contratos: el quiosco se ofrece solo de cerca (%s)" % text)
	_start(Kind.TIMED_COURIER)
	var beacon: Node3D = _runtime.beacon
	_check.call(_runtime.is_busy() and beacon.visible and beacon.is_in_group(MARKERS) \
		and beacon.get_meta(&"map_color", null) is Color \
		and beacon.global_position == Solver.yard_point(Vector2i(5, 4)),
		"contratos: E acepta y el destino se marca en el mundo y en el radar")


## Tres segundos a 60 Hz: el texto se escribe como mucho una vez por segundo. Se
## borra antes de cada tick para contar escrituras y no solo cambios.
func _label_rate() -> void:
	var changes := 0
	var last := ""
	for i in 180:
		_runtime.label.text = ""
		_runtime._physics_process(1.0 / 60.0)
		if _runtime.label.text != "":
			changes += 1
			last = _runtime.label.text
	_check.call(_runtime.label.visible and last.contains("Centro") and last.contains("0:5") \
		and changes >= 3 and changes <= 4,
		"contratos: objetivo y tiempo en pantalla, %d textos en 3 s (%s)" % [changes, last])


## La llegada la detecta el tick real del motor, no una llamada de la prueba.
func _arrive() -> void:
	_money.money = 100
	_paid = Solver.compute_contract_payout(1000, &"centro", 57.0, 60.0, 1.0, 0)
	_player.global_position = _runtime.beacon.global_position + FEET
	_runtime.set_physics_process(true)
	_wait(20)


func _arrived() -> void:
	_runtime.set_physics_process(false)
	var gain: int = _money.money - 100
	_check.call(not _runtime.is_busy() and gain > 0 and absi(gain - _paid) <= 2,
		"contratos: llegar paga una sola vez aunque el jugador se quede allí ($%d)" % gain)
	_check.call(not _runtime.beacon.visible and not _runtime.beacon.is_in_group(MARKERS) \
		and _runtime.label.text.contains("completado, +$%d" % gain),
		"contratos: al cobrar se retira el destino y se anuncia el pago")


func _abandon() -> void:
	_start(Kind.TIMED_COURIER)
	var before: int = _money.money
	_press_e()
	_check.call(_runtime.is_busy(), "contratos: una segunda E nada más aceptar no abandona")
	_runtime._physics_process(1.0)
	var prompt := _prompt_at(_runtime.boards[0].global_position + NEAR)
	_press_e()
	_check.call(prompt.contains("Abandonar") and not _runtime.is_busy() and _money.money == before \
		and _runtime.label.text.contains("abandonado"), "contratos: E en el quiosco abandona sin pagar")


func _respawn() -> void:
	_start(Kind.TIMED_COURIER)
	_meet.open(Meet.LOST_CARGO_CRATE, Solver.yard_point(Vector2i(4, 3)), 660)
	_signals.set("is_player_dead", true)
	var left: float = _runtime.director.remaining_time_s
	_runtime._physics_process(1.0)
	var frozen: bool = _runtime.director.remaining_time_s == left
	_signals.set("is_player_dead", false)
	_signals.emit_player_respawned()
	_check.call(frozen and not _runtime.is_busy() and not _runtime.beacon.is_in_group(MARKERS) \
		and _runtime.label.text.contains("has caído") and _meet.kind == Meet.NONE,
		"contratos: morir y reaparecer anula el contrato y retira el encuentro")


## La integridad sale del VehicleHealth del coche que conduce el jugador y la
## prima de discreción, de las estrellas de WantedManager.
func _vehicle_health() -> void:
	_start(Kind.CLEAN_VEHICLE_DELIVERY)
	var car := Node3D.new()
	var health := Node3D.new()
	health.name = "VehicleHealth"
	health.set_script(load(HEALTH_PATH))
	car.add_child(health)
	car.add_to_group(&"player_vehicle")
	_tree.root.add_child(car)
	health.set("health", 80.0)
	car.global_position = _runtime.beacon.global_position + FEET
	var before: int = _money.money
	_wanted.set_stars(1)
	_runtime._physics_process(0.0)
	_wanted.set_stars(0)
	_check.call(_money.money - before == Solver.compute_contract_payout(1000, &"centro", 60.0, 60.0, 0.8, 1),
		"contratos: la entrega cobra según la salud real del coche y las estrellas ($%d)" % (
			_money.money - before))
	car.free()


func _out_of_tree() -> void:
	var other: Node3D = load(RUNTIME_PATH).new()
	_tree.root.add_child(other)
	other.start(other.boards[0].offer)
	var busy: bool = other.is_busy()
	_tree.root.remove_child(other)
	_check.call(busy and not other.is_busy() and not other.beacon.is_in_group(MARKERS),
		"contratos: al salir del árbol no queda contrato ni marca")
	other.free()
