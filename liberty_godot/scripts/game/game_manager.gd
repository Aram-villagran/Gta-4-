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
const CLUB_BUILD_Y := -200.0

const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")

@onready var player = $Player
@onready var camera_rig = $CameraRig
@onready var hud = $HUD
@onready var club_entrance: Node3D = $ClubEntrance
@onready var pay_n_spray: Node3D = get_node_or_null("PayNSpray")

var _vehicle = null
var _near = null
var _near_club := false
var _in_club := false
var _club = null
var _club_scene: PackedScene = null
var _return_position := Vector3.ZERO
var _notice := ""
var _notice_timer := 0.0


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_player(player)
	hud.set_prompt("")
	_club_scene = load("res://scenes/interior/nightclub.tscn")
	GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)
	_setup_systems()


## Módulos de las Rebanadas 6 y 7: policía, emergencias, testigos y expansión.
func _setup_systems() -> void:
	for spec in [["PoliceEscalation", "res://scripts/police/police_escalation.gd"], ["EmergencyServices", "res://scripts/emergency/dispatcher.gd"], ["WitnessSystem", "res://scripts/pedestrian/witness_system.gd"], ["Slice7World", "res://scripts/world/slice7_bootstrap.gd"]]:
		var system := Node3D.new(); system.name = spec[0]; system.set_script(load(spec[1])); add_child(system)


func _physics_process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer -= delta
	if GlobalSignals.is_player_dead:
		hud.set_prompt("")
		return
	if _in_club:
		return
	var garage_prompt := _garage_prompt()
	var hub_prompt := _interact_prompt()
	if _vehicle != null:
		hud.set_prompt(_notice if _notice_timer > 0.0 else (garage_prompt if garage_prompt != "" else (hub_prompt if hub_prompt != "" else PROMPT_EXIT)))
		_near = null; _near_club = false
		return

	_near = _nearest_vehicle()
	_near_club = _is_near_club()

	if _near != null: hud.set_prompt(PROMPT_ENTER)
	elif _near_club: hud.set_prompt(PROMPT_CLUB)
	elif garage_prompt != "": hud.set_prompt(garage_prompt)
	elif hub_prompt != "": hud.set_prompt(hub_prompt)
	else: hud.set_prompt("")


## Texto del comercio o punto de interés más cercano (Rebanada 7).
func _interact_prompt() -> String:
	var hub = get_node_or_null("Slice7World/InteractHub")
	return hub.prompt_for(player) if hub != null else ""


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
		_exit_vehicle()
	elif _near != null:
		_enter_vehicle(_near)
	elif _near_club:
		_enter_club()
	elif _interact_prompt() != "":
		_interact()


func _nearest_vehicle():
	var best = null
	var best_distance := ENTER_RANGE
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node.is_in_group("wrecks"):
			continue
		var distance: float = player.global_position.distance_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _is_near_club() -> bool:
	if club_entrance == null: return false
	return player.global_position.distance_to(club_entrance.global_position) < CLUB_RANGE


func _enter_vehicle(vehicle) -> void:
	# El conductor civil puede reaccionar al robo antes de ceder el coche.
	var reaction = vehicle.get_node_or_null("TheftReaction")
	if reaction != null and vehicle.is_in_group("traffic") \
			and reaction.has_method("intercept") and reaction.intercept(player) \
			and reaction.has_method("message"):
		_notify(reaction.message())
	_vehicle = vehicle
	var was_traffic: bool = vehicle.is_in_group("traffic")
	if vehicle.get("controlled") != null: vehicle.controlled = true
	vehicle.engine_force = 0.0; vehicle.brake = 0.0
	vehicle.add_to_group("player_vehicle")
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null:
		if extras.has_signal("ejected") and not extras.ejected.is_connected(_on_ejected):
			extras.ejected.connect(_on_ejected.bind(vehicle))
		if extras.has_method("set_driver"):
			extras.set_driver(player)
	player.active = false
	player.visible = false
	player.set_collision_enabled(false)
	player.global_position = vehicle.global_position + Vector3.UP * 1.4
	player.velocity = Vector3.ZERO
	camera_rig.set_target(vehicle, true)
	hud.set_vehicle(vehicle)
	hud.set_prompt(PROMPT_EXIT)
	if was_traffic:
		WantedManager.add_crime("vehicle_stolen")


func _exit_vehicle() -> void:
	var vehicle = _vehicle
	if vehicle == null:
		return
	vehicle.remove_from_group("player_vehicle")
	if vehicle.get("controlled") != null: vehicle.controlled = false
	vehicle.engine_force = 0.0
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("clear_driver"):
		extras.clear_driver()
	var door: Vector3 = vehicle.global_transform.basis * Vector3(-1.4, 0.0, 0.4)
	player.global_position = vehicle.global_position + door + Vector3.UP * 0.9
	player.velocity = Vector3.ZERO
	player.visible = true
	player.active = true
	player.set_collision_enabled(true)
	_vehicle = null
	_near = null
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_prompt("")


## El coche que conduce el jugador ha explotado: lo expulsa antes de
## convertirlo en chatarra y lo mata con el impulso de la onda.
func _on_vehicle_destroyed(vehicle) -> void:
	if vehicle != _vehicle:
		return
	vehicle.remove_from_group("player_vehicle")
	if vehicle.get("controlled") != null:
		vehicle.controlled = false
	vehicle.engine_force = 0.0
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("clear_driver"):
		extras.clear_driver()
	var door: Vector3 = vehicle.global_transform.basis * Vector3(-1.6, 0.0, 0.4)
	player.global_position = vehicle.global_position + door + Vector3.UP * 1.0
	player.velocity = Vector3.ZERO
	player.visible = true
	player.set_collision_enabled(true)
	_vehicle = null
	_near = null
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_prompt("")
	var blast: Vector3 = vehicle.global_transform.basis * Vector3(-3.0, 1.5, 0.0)
	player.take_damage(500.0, blast)


## Eyección por parabrisas: el conductor sale despedido por delante del cofre
## con un ragdoll visible y la cámara vuelve al peatón.
func _on_ejected(direction: Vector3, vehicle) -> void:
	if vehicle != _vehicle:
		return
	vehicle.remove_from_group("player_vehicle")
	vehicle.controlled = false
	vehicle.engine_force = 0.0
	vehicle.brake = 900.0
	var extras = vehicle.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("clear_driver"):
		extras.clear_driver()
	var launch: Vector3 = vehicle.global_position \
		+ vehicle.global_transform.basis * Vector3(0.0, 1.15, -2.3)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.24, 0.28, 0.42)
	RagdollSpawner.spawn(get_tree().root,
		Transform3D(Basis(), launch + direction * 2.2), material,
		direction * 7.0 + Vector3.UP * 3.0, 4.0)
	player.global_position = launch
	player.velocity = direction * 5.0 + Vector3.UP * 3.5
	player.visible = true
	player.active = true
	player.set_collision_enabled(true)
	player.take_damage(12.0, direction, false)
	_vehicle = null
	_near = null
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	_notify(PROMPT_EJECT)


func _notify(text: String) -> void:
	_notice = text
	_notice_timer = 1.8
	hud.set_prompt(text)


func _enter_club() -> void:
	_in_club = true
	_return_position = player.global_position
	if _club == null:
		_club = _club_scene.instantiate()
		_club.position = Vector3(0.0, CLUB_BUILD_Y, 0.0)
		add_child(_club)
		_club.setup(player)
		_club.set_process(false)
	_club.set_process(true)
	_club.set_music_active(true)
	player.visible = true
	player.active = true
	player.set_collision_enabled(true)
	player.global_position = _club.global_position + Vector3(0.0, 1.2, 10.0)
	player.velocity = Vector3.ZERO
	camera_rig.set_target(player, false)
	GlobalSignals.emit_enter_interior("club")
	hud.set_prompt("E — Salir del club")


func _try_exit_club() -> void:
	_in_club = false
	if _club != null:
		_club.set_process(false)
		_club.set_music_active(false)
	player.global_position = _return_position
	player.velocity = Vector3.ZERO
	GlobalSignals.emit_exit_interior()
	hud.set_prompt("")