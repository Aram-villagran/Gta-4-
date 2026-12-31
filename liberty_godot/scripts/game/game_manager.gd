extends Node3D
## Raíz del distrito jugable. Alterna el control entre el peatón y cualquier
## vehículo cercano del grupo "vehicles", gestiona la entrada/salida del club
## nocturno y mantiene cámara, HUD y cursor sincronizados.

const ENTER_RANGE := 4.5
const CLUB_RANGE := 3.5
const PROMPT_ENTER := "E — Subir al vehículo"
const PROMPT_EXIT := "E — Bajar del vehículo"
const PROMPT_CLUB := "E — Entrar al Club The Triangle"
const PROMPT_EJECT := "¡Sin cinturón! Has salido eyectado por el parabrisas"
const PROMPT_INTERVAL := 0.1

const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const ClubTransition := preload("res://scripts/game/club_transition.gd")
const ExitPrompt := preload("res://scripts/ui/exit_prompt.gd")
const MxFleetIdentity := preload("res://scripts/vehicle/mx_fleet_identity.gd")

@onready var player = $Player
@onready var camera_rig = $CameraRig
@onready var hud = $HUD
@onready var club_entrance: Node3D = $ClubEntrance
@onready var pay_n_spray: Node3D = get_node_or_null("PayNSpray")

var _vehicle = null
var _near = null
var _near_club := false
var _in_club := false
var _club: Node3D = null
var _club_scene: PackedScene = null
var _return_position := Vector3.ZERO
var _notice := ""
var _notice_timer := 0.0
var _garage_text := ""
var _hub_text := ""
var _prompt_accum := 0.0
var _eject_callables: Dictionary = {}
var _exit_prompt := ExitPrompt.new()

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_player(player)
	hud.set_prompt("")
	_club_scene = load("res://scenes/interior/nightclub.tscn")
	GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	GlobalSignals.vehicle_sunk.connect(_on_vehicle_sunk)
	GlobalSignals.player_respawned.connect(_leave_parked_vehicle)
	_setup_systems()

## Módulos de las Rebanadas 6 y 7: policía, emergencias, testigos y expansión.
func _setup_systems() -> void:
	for spec in [["PoliceEscalation", "res://scripts/police/police_escalation.gd"], ["EmergencyServices", "res://scripts/emergency/dispatcher.gd"], ["WitnessSystem", "res://scripts/pedestrian/witness_system.gd"], ["CrimeAcousticBridge", "res://scripts/police/crime_acoustic_bridge.gd"], ["Slice7World", "res://scripts/world/slice7_bootstrap.gd"]]:
		var system := Node3D.new()
		system.name = spec[0]
		system.set_script(load(spec[1]))
		add_child(system)

func _physics_process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer -= delta
	if GlobalSignals.is_player_dead:
		_prompt_accum = PROMPT_INTERVAL
		hud.set_prompt("")
		return
	if _in_club:
		return
	_prompt_accum += delta
	if _prompt_accum >= PROMPT_INTERVAL:
		_prompt_accum = 0.0
		_refresh_near()
	if _vehicle != null:
		hud.set_prompt(_notice if _notice_timer > 0.0 else (_garage_text if _garage_text != "" else (_hub_text if _hub_text != "" else (PROMPT_EXIT if _exit_prompt.step(delta, ExitPrompt.kmh_of(_vehicle)) else ""))))
		_near = null
		_near_club = false
		return
	if _near != null: hud.set_prompt(PROMPT_ENTER)
	elif _near_club: hud.set_prompt(PROMPT_CLUB)
	elif _garage_text != "": hud.set_prompt(_garage_text)
	elif _hub_text != "": hud.set_prompt(_hub_text)
	else: hud.set_prompt("")

## Barrido de candidatos a ~10 Hz. Entre ticks se reutiliza lo cacheado.
func _refresh_near() -> void:
	_garage_text = _garage_prompt()
	_hub_text = _interact_prompt()
	if _vehicle == null:
		_near = _nearest_vehicle()
		_near_club = _is_near_club()

## Texto del comercio o punto de interés más cercano (Rebanada 7).
func _interact_prompt() -> String:
	var hub = get_node_or_null("Slice7World/InteractHub")
	return hub.get_prompt(player) if hub != null else ""

## ¿El prompt activo solo tiene sentido dentro del coche? Entonces pulsar E
## interactúa (carrera, aparcar en el refugio, mejoras) en vez de bajarse.
func _hub_requires_vehicle() -> bool:
	var hub = get_node_or_null("Slice7World/InteractHub")
	if hub == null or not hub.has_method("active_requires_vehicle"):
		return false
	return bool(hub.active_requires_vehicle())

func _interact() -> void:
	var hub = get_node_or_null("Slice7World/InteractHub")
	if hub == null:
		return
	var text: String = hub.interact(player)
	if text != "":
		_notify(text)

func _garage_prompt() -> String:
	if pay_n_spray == null or not pay_n_spray.has_method("get_prompt"): return ""
	return pay_n_spray.get_prompt()

func _unhandled_input(event: InputEvent) -> void:
	if GlobalSignals.is_ui_blocking():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E:
				_toggle_action()
			KEY_V:
				if _vehicle != null:
					_notify("V — " + camera_rig.cycle_mode())
			KEY_ESCAPE:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventJoypadButton and event.pressed \
			and event.button_index == JOY_BUTTON_Y and _vehicle != null:
		_notify("V — " + camera_rig.cycle_mode())

func _toggle_action() -> void:
	if GlobalSignals.is_player_dead:
		return
	if player.is_boarding():
		return
	_refresh_near()
	if _in_club:
		var station := ""
		if _club != null:
			station = _club.get_near_station()
		if station == "exit":
			_try_exit_club()
		elif station != "":
			_club.interact()
		else:
			_try_exit_club()
	elif _vehicle != null:
		if _hub_requires_vehicle():
			_interact()
			_leave_parked_vehicle()
		else:
			_exit_vehicle()
	elif VehicleAccess.can_board(_near):
		_enter_vehicle(_near)
	elif _near_club:
		_enter_club()
	elif _interact_prompt() != "":
		_interact()

## El piso franco, el taller y el hospital dejan al jugador a pie (active) sin saber
## si conducía: sin soltar el coche aquí, el asiento lo arrastraba de vuelta.
func _leave_parked_vehicle() -> void:
	if player.active and is_instance_valid(_vehicle):
		_release_driven_vehicle(_vehicle, VehicleAccess.PARK_BRAKE, player.global_position, Vector3.ZERO)

func _nearest_vehicle():
	var best = null
	var best_distance := ENTER_RANGE * ENTER_RANGE
	for node in AiScheduler.nodes(&"vehicles"):
		if not VehicleAccess.can_board(node):
			continue
		var distance: float = player.global_position.distance_squared_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best

func _is_near_club() -> bool:
	if club_entrance == null: return false
	return player.global_position.distance_to(club_entrance.global_position) < CLUB_RANGE

func _enter_vehicle(vehicle) -> void:
	if player.is_dead() or not VehicleAccess.can_board(vehicle):
		return
	var notice := MxFleetIdentity.label_of(vehicle)
	# El conductor civil puede reaccionar al robo antes de ceder el coche.
	var reaction = vehicle.get_node_or_null("TheftReaction")
	if reaction != null and vehicle.is_in_group("traffic") \
			and reaction.has_method("intercept") and reaction.intercept(player) \
			and reaction.has_method("message"):
		notice = "%s · %s" % [notice, reaction.message()]
	_vehicle = vehicle
	var was_traffic: bool = vehicle.is_in_group("traffic")
	VehicleAccess.take(vehicle)
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null:
		if extras.has_signal("ejected"):
			var cb := _eject_callable(extras, vehicle)
			if not extras.ejected.is_connected(cb):
				extras.ejected.connect(cb)
		if extras.has_method("set_driver"):
			extras.set_driver(player)
	player.board_vehicle(vehicle)
	hud.set_vehicle(vehicle)
	_exit_prompt.board()
	if notice != "": _notify(notice)
	if was_traffic:
		GlobalSignals.emit_theft_attempt(vehicle)  # solo es delito si alguien lo ve

func _exit_vehicle() -> void:
	var vehicle = _vehicle
	if vehicle == null:
		return
	VehicleAccess.release(vehicle)
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("clear_driver"):
		extras.clear_driver()
	player.leave_vehicle(vehicle)
	_vehicle = null
	_near = null
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_prompt("")

## El coche que conduce el jugador ha explotado: lo expulsa antes de
## convertirlo en chatarra y lo mata con el impulso de la onda.
func _on_vehicle_destroyed(vehicle) -> void:
	if not _eject_driver(vehicle):
		return
	var blast: Vector3 = vehicle.global_transform.basis * Vector3(-3.0, 1.5, 0.0)
	player.take_damage(500.0, blast)

## El coche conducido se hundió del todo en el puerto: expulsa al jugador
## igual que una destrucción, pero sin la onda expansiva (WORLD-4).
func _on_vehicle_sunk(vehicle) -> void:
	_eject_driver(vehicle)

func _eject_driver(vehicle) -> bool:
	if vehicle != _vehicle:
		return false
	var door: Vector3 = vehicle.global_transform.basis * Vector3(-1.6, 0.0, 0.4)
	_release_driven_vehicle(vehicle, 0.0, vehicle.global_position + door + Vector3.UP * 1.0, Vector3.ZERO)
	hud.set_prompt("")
	return true

## Eyección por parabrisas: el protagonista real sale despedido por delante del
## cofre y la cámara vuelve al peatón. El ragdoll solo nace si el golpe lo mata.
func _on_ejected(direction: Vector3, vehicle) -> void:
	if vehicle != _vehicle:
		return
	var launch: Vector3 = vehicle.global_position \
		+ vehicle.global_transform.basis * Vector3(0.0, 1.15, -2.3)
	_release_driven_vehicle(vehicle, 900.0, launch, direction * 5.0 + Vector3.UP * 3.5)
	player.active = true
	player.take_damage(12.0, direction, false)
	_notify(PROMPT_EJECT)

func _release_driven_vehicle(vehicle, impulse_cap: float, pos: Vector3, vel: Vector3) -> void:
	VehicleAccess.release(vehicle, impulse_cap)
	player.get_node(^"VehicleBoarding").cancel_driving()
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("clear_driver"):
		extras.clear_driver()
	player.global_position = pos
	player.velocity = vel
	player.visible = true
	player.set_collision_enabled(true)
	_vehicle = null
	_near = null
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)

func _notify(text: String) -> void:
	_notice = text
	_notice_timer = 1.8
	hud.set_prompt(text)

func _eject_callable(extras: Node, vehicle: Node) -> Callable:
	var eid: int = extras.get_instance_id()
	if _eject_callables.has(eid):
		return _eject_callables[eid] as Callable
	for key in _eject_callables.keys():
		if not is_instance_id_valid(int(key)):
			_eject_callables.erase(key)
	var cb := _on_ejected.bind(vehicle)
	_eject_callables[eid] = cb
	return cb

func _enter_club() -> void:
	_in_club = true
	_return_position = player.global_position
	_club = ClubTransition.enter(self, _club_scene, _club, player, camera_rig, hud)

func _try_exit_club() -> void:
	_in_club = false
	ClubTransition.exit(_club, player, _return_position, hud)