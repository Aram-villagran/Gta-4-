extends Node3D
## Raíz del distrito jugable. Alterna el control entre el peatón y cualquier
## vehículo cercano del grupo "vehicles", gestiona la entrada/salida del club
## nocturno y mantiene cámara, HUD y cursor sincronizados.

const ENTER_RANGE := 4.5
const CLUB_RANGE := 3.5
const PROMPT_ENTER := "E — Subir al vehículo"
const PROMPT_EXIT := "E — Bajar del vehículo"
const PROMPT_CLUB := "E — Entrar al Club The Triangle"
const CLUB_BUILD_Y := -200.0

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


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera_rig.set_target(player, false)
	hud.set_vehicle(null)
	hud.set_player(player)
	hud.set_prompt("")
	_club_scene = load("res://scenes/interior/nightclub.tscn")


func _physics_process(_delta: float) -> void:
	if _in_club:
		return
	var garage_prompt := _garage_prompt()
	if _vehicle != null:
		hud.set_prompt(garage_prompt if garage_prompt != "" else PROMPT_EXIT)
		_near = null
		_near_club = false
		return

	_near = _nearest_vehicle()
	_near_club = _is_near_club()

	if _near != null:
		hud.set_prompt(PROMPT_ENTER)
	elif _near_club:
		hud.set_prompt(PROMPT_CLUB)
	elif garage_prompt != "":
		hud.set_prompt(garage_prompt)
	else:
		hud.set_prompt("")


func _garage_prompt() -> String:
	if pay_n_spray == null or not pay_n_spray.has_method("get_prompt"):
		return ""
	return pay_n_spray.get_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E:
				_toggle_action()
			KEY_ESCAPE:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _toggle_action() -> void:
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


func _nearest_vehicle():
	var best = null
	var best_distance := ENTER_RANGE
	for node in get_tree().get_nodes_in_group("vehicles"):
		var distance: float = player.global_position.distance_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _is_near_club() -> bool:
	if club_entrance == null:
		return false
	return player.global_position.distance_to(club_entrance.global_position) < CLUB_RANGE


func _enter_vehicle(vehicle) -> void:
	_vehicle = vehicle
	var was_traffic: bool = vehicle.is_in_group("traffic")
	if vehicle.get("controlled") != null:
		vehicle.controlled = true
	vehicle.engine_force = 0.0
	vehicle.brake = 0.0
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
	if vehicle.get("controlled") != null:
		vehicle.controlled = false
	vehicle.engine_force = 0.0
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