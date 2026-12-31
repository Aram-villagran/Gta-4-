extends Node3D
## Director de los encargos de los cuatro contactos: pone a cada uno en su
## banqueta, lleva la única misión activa sobre los sistemas del juego (jugador,
## coches, búsqueda, carrera callejera y puerto) y paga una sola vez.
## Trabaja a 10 Hz con un Timer: nada corre por frame. Las reglas viven en
## contact_arc_solver.gd, lo que se lee del juego en contact_game_reader.gd, lo
## visible en contact_mission_view.gd, los vehículos en contact_motor_pool.gd y los
## favores en contact_perks.gd.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const Solver := preload("res://scripts/world/contact_arc_solver.gd")
const ContactNpc := preload("res://scripts/world/contact_npc.gd")
const View := preload("res://scripts/world/contact_mission_view.gd")
const MotorPool := preload("res://scripts/world/contact_motor_pool.gd")
const Perks := preload("res://scripts/world/contact_perks.gd")
const Reader := preload("res://scripts/world/contact_game_reader.gd")

const TICK := 0.1
const SAVE_ID := "contact_arcs"
const ERRAND := &"encargo"
const SEE_RANGE := 120.0
## Dónde espera un coche como el pedido si no queda ninguno en la calle.
const SPARE_STOP := [185, 5647.2]
const ABANDON_KEY := KEY_BACKSPACE

var reputation := {}
var contacts := {}
## Contacto y misión en curso, o &"" y {}.
var active: StringName = &""
var mission := {}
var step := 0
var time_left := 0.0
var held := 0.0
var pending: Array[Vector3] = []
var view: Node3D = null
var pool: Node3D = null
var perks: RefCounted = null

var _reader := Reader.new()
var _player = null


func _ready() -> void:
	reputation = Solver.sanitize(null)
	pool = MotorPool.new()
	pool.name = "MotorPool"
	add_child(pool)
	view = View.new()
	view.name = "View"
	add_child(view)
	perks = Perks.new(pool)
	for id: StringName in Solver.CONTACTS:
		var contact := ContactNpc.new()
		contact.setup(id, self, perks)
		add_child(contact)
		contacts[id] = contact
	_refresh_offers()
	var timer := Timer.new()
	timer.name = "Tick"
	timer.wait_time = TICK
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	timer.autostart = true
	timer.timeout.connect(LightFrame.run.bind(tick.bind(TICK)))
	add_child(timer)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == ABANDON_KEY \
			and is_busy() and not GlobalSignals.is_ui_blocking():
		abandon()


# --- Conversación ------------------------------------------------------------

func is_busy() -> bool:
	return not mission.is_empty()


func arc_closed(id: StringName) -> bool:
	return Solver.is_closed(reputation[id])


func player_car():
	return get_tree().get_first_node_in_group(&"player_vehicle")


## E junto a un contacto: su favor si el arco está cerrado o su siguiente encargo.
func talk(id: StringName, player) -> void:
	if arc_closed(id):
		view.say(perks.use(id, player, player_car()))
	elif not is_busy():
		_accept(id, player)


func _accept(id: StringName, player) -> void:
	var next := Solver.open_mission(id, reputation[id])
	var bay: Vector3 = Solver.CONTACTS[id]["bay"]
	pool.retire(ERRAND)
	if next.has("clean") and WantedManager.stars > 0:
		view.say("%s: primero pierde a la policía" % _name_of(id))
		return
	if next.has("car") and not pool.is_clear(bay):
		view.say("%s: despeja la salida del patio para sacar el vehículo" % _name_of(id))
		return
	_player = player
	active = id
	mission = next
	step = 0
	time_left = next.get("time", 0.0)
	if next.has("car"):
		pool.lend(ERRAND, next["car"], bay)
	elif next.has("wants") and Reader.nearest_of(next["wants"], player.global_position) == null:
		pool.lend(ERRAND, next["wants"], Solver.place(SPARE_STOP))
	_refresh_offers()
	_open_step()


## Avisos de los contactos: solo cambian al aceptar, cerrar o cargar.
func _refresh_offers() -> void:
	for id: StringName in contacts:
		var next := Solver.open_mission(id, reputation[id])
		if is_busy():
			contacts[id].offer = "Termina primero el encargo de %s" % _name_of(active)
		elif not next.is_empty():
			contacts[id].offer = "E — %s: %s ($%d)" % [_name_of(id), next["title"], next["pay"]]


func _name_of(id: StringName) -> String:
	return Solver.CONTACTS[id]["name"]


# --- Misión en curso ---------------------------------------------------------

func tick(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player")
		if _player == null:
			return
	var here: Vector3 = _player.global_position
	pool.tick(here)
	view.tick(delta)
	for id: StringName in contacts:
		contacts[id].visible = here.distance_to(contacts[id].global_position) < SEE_RANGE
	if is_busy():
		_advance(delta)


func _advance(delta: float) -> void:
	if GlobalSignals.is_player_dead:
		_close("Has caído: encargo anulado")
		return
	if _player.is_boarding():
		return  # a media puerta no se puede bajar a nadie: el reloj espera
	time_left = maxf(time_left - delta, 0.0)
	var current: Dictionary = mission["steps"][step]
	var sense := _reader.sense
	_reader.read(_player, player_car(), pool.lent(ERRAND), current["kind"])
	var reason := Solver.failure(mission, sense, time_left)
	if reason != "":
		_close("Encargo fallido: %s" % reason)
		return
	held = Solver.hold(current, sense, held, delta)
	var hit := Solver.reached(mission, current, sense, pending)
	if hit >= 0:
		pending.remove_at(hit)
		_mark(current)
	if Solver.is_done(current, sense, held, pending.size()):
		_end_step(current)
	elif mission.has("wants"):
		_point_to_wanted(current)
	if is_busy():
		_show()


func _open_step() -> void:
	var current: Dictionary = mission["steps"][step]
	held = 0.0
	_reader.open_step()
	pending.clear()
	for stop: Array in current.get("stops", []):
		pending.append(Solver.place(stop))
	_mark(current)
	_show()


func _mark(current: Dictionary) -> void:
	var lit := pending.size() if current.has("any") else mini(pending.size(), 1)
	for i in lit:
		view.mark(i, pending[i], current["tag"], current.has("crate"))
	view.unmark(lit)


func _end_step(current: Dictionary) -> void:
	if current.has("hoist"):
		_hoist()
	if current.has("heat"):
		WantedManager.set_stars(maxi(WantedManager.stars, current["heat"]))
	step += 1
	if step < mission["steps"].size():
		_open_step()
	else:
		_pay()


func _show() -> void:
	view.progress(_name_of(active), mission, step, time_left, held, pending.size())


## El encargo se cierra antes de pagar: ya nada puede volver a cobrarlo.
func _pay() -> void:
	var id := active
	var amount := int(mission["pay"])
	var text := "%s: %s cumplido, +$%d" % [_name_of(id), mission["title"], amount]
	reputation[id] = Solver.reputation_after(reputation[id])
	_clear()
	GlobalMoney.add(amount)
	SfxManager.play_money(_player.global_position)
	view.say("%s · Reputación %d/100%s" % [text, reputation[id],
		"\nTe debe un favor: vuelve a verle" if arc_closed(id) else ""])
	preload("res://scripts/world/save_session.gd").autosave(self)


func abandon() -> void:
	if not _player.is_boarding():
		_close("Encargo abandonado")


## Fallo, muerte o abandono: sin castigo, el contacto lo vuelve a ofrecer.
func _close(text: String) -> void:
	var id := active
	_hoist()
	_clear()
	view.say("%s. Habla con %s para repetirlo" % [text, _name_of(id)])


## El vehículo prestado vuelve a su dueño al cobrar, fallar o abandonar: quien lo
## conduce se baja y ya no puede volver a subir.
func _take_back() -> void:
	var vehicle: VehicleBody3D = pool.lent(ERRAND)
	if vehicle != null and vehicle == player_car() and not GlobalSignals.is_player_dead:
		get_node(^"../..").call(&"_exit_vehicle")
	pool.hand_over(ERRAND)


func _clear() -> void:
	_take_back()
	mission = {}
	active = &""
	pending.clear()
	view.clear()
	_refresh_offers()


## A quien nada lo sube a la orilla: la cita no espera a que salga braceando.
func _hoist() -> void:
	if is_instance_valid(_player) and _player.is_swimming() and not GlobalSignals.is_player_dead:
		get_tree().get_first_node_in_group(&"harbor_water").return_to_shore(_player)


## Mientras no conduzca la clase pedida, la baliza va sobre el coche más cercano.
func _point_to_wanted(current: Dictionary) -> void:
	if _reader.sense.car_class == mission["wants"]:
		_mark(current)
		return
	var target := Reader.nearest_of(mission["wants"], _player.global_position)
	if target == null:
		view.unmark()
	else:
		view.mark(0, target.global_position, "Este sirve")


# --- Guardado ----------------------------------------------------------------

## Registra la sección en un SaveService. Guarda solo la reputación: la misión a
## medias no se conserva y los favores se deducen de los arcos cerrados.
func register_save(service: SaveService) -> bool:
	return service.register_section(SAVE_ID, capture_state, restore_state)


func capture_state() -> Dictionary:
	var out := {}
	for id: StringName in reputation:
		out[String(id)] = reputation[id]
	return out


func restore_state(saved: Dictionary) -> void:
	if is_busy():
		_clear()
	reputation = Solver.sanitize(saved)
	_refresh_offers()
