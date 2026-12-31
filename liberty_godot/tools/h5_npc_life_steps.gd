extends RefCounted
## Pasos de h5_npc_life_checks.gd con el jugador ya en Chihuahua y el Timer del
## módulo parado: mudanzas fuera de la vista, charla, sustos y globos.

const Solver := preload("res://scripts/pedestrian/npc_bark_solver.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const Event := Solver.Event

var _life: Node = null
var _barks: Node = null
var _player: Node3D = null
var _check: Callable = Callable()
var _tree: SceneTree = null
var _signals: Node = null
var _origin := Vector3.ZERO

func run(life: Node, player: Node3D, check_cb: Callable) -> void:
	_life = life
	_player = player
	_check = check_cb
	_tree = life.get_tree()
	_barks = life.call("barks")
	_signals = _tree.root.get_node("GlobalSignals")
	_origin = player.global_position
	await _moves()
	await _talk()
	_event_barks()
	_silence()
	var buried := _tree.create_timer(10.5, false)  # el cuerpo dura 10 s
	await _scares()
	if buried.time_left > 0.0: await buried.timeout
	await _regroup()

func _frames(count: int) -> void:
	for _i in count: await _tree.physics_frame

## Pareja puesta más cercana al jugador.
func _crew():
	var gap := func(crew): return crew.at.distance_to(_player.global_position) if crew.members[0].posed and crew.members[1].posed else INF
	return _life.call("crews").reduce(func(best, crew): return crew if gap.call(crew) < gap.call(best) else best)

## Acaba las huidas y fuerza el reparto de un teletransporte.
func _regroup() -> void:
	for npc in _tree.get_nodes_in_group(&"npc_figurants"):
		npc.revive()
		npc._state_timer = 99.0
	_player.global_position = _origin
	await _frames(4)
	_life.set("_last", Vector3.INF)
	_life.call("refresh")
	_life.set("_arrived", 0)

func _moves() -> void:
	var camera := Camera3D.new()
	_life.add_child(camera)
	var game_camera := _life.get_viewport().get_camera_3d()
	camera.make_current()
	var moved := 0
	var unseen := true
	var hidden := func(at): return at.distance_to(_player.global_position) > 90.0 or not camera.is_position_in_frustum(at + Vector3.UP)
	for step in 24:
		_player.global_position = _origin + Vector3.LEFT * (step / 6) * 40.0
		camera.look_at_from_position(_player.global_position + Vector3.UP, _origin + Vector3(cos(step), 0.0, sin(step)) * 400.0)
		var old: Array = _life.call("crews").map(func(crew): return crew.at)
		_life.call("refresh")
		for i in old.size():
			var now: Vector3 = _life.call("crews")[i].at
			if now == old[i]: continue
			moved += 1
			unseen = unseen and hidden.call(old[i]) and hidden.call(now)
	_check.call(moved > 0 and unseen, "h5 npcs: las parejas se mudan (%d veces) solo fuera de la vista" % moved)
	var still := _tree.get_nodes_in_group(&"npc_figurants").filter(func(npc): return not npc.is_animated()).size()
	_check.call(still > 0 and still < 12, "h5 npcs: solo se animan los que se ven (%d detenidos)" % still)
	game_camera.make_current()
	camera.free()
	await _regroup()

func _talk() -> void:
	var npc: CharacterBody3D = _crew().members[0]
	var hub: Node = _life.get_node("../NpcInteraction")
	var weapons: Node = _player.get_node("WeaponSystem")
	var slot: int = weapons.current_slot()
	weapons.select_slot(-1)
	var yaw := npc.rotation.y
	_player.global_position = npc.global_position + npc.global_basis.z * 1.5  # sin peatones de paso más cerca
	var passers := _tree.get_nodes_in_group(&"pedestrians").filter(func(ped): return ped.visible)
	for ped in passers: ped.visible = false
	var found: bool = hub.nearest(_player) == npc and hub.get_prompt(_player) == hub.PROMPT_TALK
	hub.interact(_player)
	for ped in passers: ped.visible = true
	_check.call(found, "h5 npcs: «E — Hablar» alcanza al figurante")
	await _frames(60)
	var facing: float = (-npc.global_basis.z).dot(npc.global_position.direction_to(_player.global_position))
	await _frames(180)
	_check.call(facing > 0.8 and npc.posed and absf(angle_difference(npc.rotation.y, yaw)) < 0.1,
		"h5 npcs: se gira a hablar (%.2f) y vuelve a su sitio (%s, en su puesto: %s)" % [facing, npc.get_state(), npc.posed])
	weapons.select_slot(slot)

## Sin enfriamientos, ¿el suceso saca una de sus frases?
func _heard(event: int, cause: Callable) -> bool:
	_barks.hush()
	_barks.set("_ready_at", 0)
	for npc in _tree.get_nodes_in_group(&"npc_figurants") + _tree.get_nodes_in_group(&"pedestrians"):
		npc.remove_meta(&"bark_ms")
	cause.call()
	var line: String = _barks.shown_line()
	var known: Array = Solver.BY_DISTRICT[event].get(
		CityConfig.neighborhood_at(_player.global_position), Solver.BY_DISTRICT[event][&"residencial"]).duplicate()
	for about in Solver.BY_RIDE.get(event, {}).values(): known.append_array(about)
	return known.has(line) and _barks.last_event == event

func _event_barks() -> void:
	var npc: Node3D = _crew().members[0]
	_player.global_position = npc.global_position - npc.global_basis.x * 4.0
	var weather := _tree.get_first_node_in_group(&"weather_system")
	var wanted := _tree.root.get_node("WantedManager")
	var clock := _tree.root.get_node("DayNight")
	var time: float = clock.time_of_day
	weather.set_storm(false)
	clock.set_time(0.0)
	_check.call(_heard(Event.GREETING, func(): _life.call("refresh")), "h5 npcs: saludan al pasar a pie: «%s»" % _barks.last_line)
	var label: Label3D = _barks.get("_labels")[0]
	var speaker: Node3D = _barks.get("_speakers")[0]
	_check.call(label.visible and label.global_position.distance_to(speaker.global_position + Vector3.UP * 1.3) < 0.1,
		"h5 npcs: el globo sale sobre la cabeza de quien habla")
	_barks.hush()
	_check.call(not _barks.say(Event.CRASH), "h5 npcs: el enfriamiento global evita que se pisen")
	_barks.set("_ready_at", 0)
	_check.call(not _barks.call("_can_speak", speaker), "h5 npcs: quien acaba de hablar descansa")
	var car := VehicleBody3D.new()
	_life.add_child(car)
	var causes := {
		"el choque": [Event.CRASH, func(): _signals.vehicle_crash.emit(car, 1.0)],
		"la persecución": [Event.CHASE, func(): wanted.set_stars(1)],
		"la noche": [Event.NIGHT, func(): clock.set_time(clock.day_length * 0.5)],
		"la lluvia": [Event.RAIN, func(): weather.set_storm(true)],
		"el coche rápido": [Event.FAST_CAR, func(): _drive(_player.global_position + Vector3(0, 0, -16), Vector3(0, 0, 18))]}
	for cause: String in causes:
		var heard := _heard(causes[cause][0], causes[cause][1])
		_check.call(heard, "h5 npcs: comentan %s: «%s»" % [cause, _barks.last_line])
	car.free()
	wanted.clear_wanted()
	clock.set_time(time)
	weather.set_storm(false)

## Un tick del módulo con el jugador al volante de un coche a esa velocidad.
func _drive(from: Vector3, velocity: Vector3) -> void:
	var others := _tree.get_nodes_in_group(&"player_vehicle")
	for other in others: other.remove_from_group(&"player_vehicle")
	var car := RigidBody3D.new()
	_life.add_child(car)
	car.global_position = from
	car.linear_velocity = velocity
	car.add_to_group(&"player_vehicle")
	_player.active = false
	_life.call("refresh")
	_player.active = true
	car.free()
	for other in others: other.add_to_group(&"player_vehicle")

func _silence() -> void:
	var crash := func(): _barks.say(Event.CRASH)
	_signals.is_player_dead = true
	var dead := _heard(Event.CRASH, crash)
	_signals.is_player_dead = false
	_signals.enter_interior.emit("prueba")
	var inside := _heard(Event.CRASH, crash)
	_signals.exit_interior.emit()
	_check.call(not dead and not inside and _heard(Event.CRASH, crash),
		"h5 npcs: callan con el jugador muerto o en un interior y hablan al salir")
	_barks.get("_speakers")[0] = Node3D.new()  # un peatón de paso que se libera
	_barks.get("_speakers")[0].free()
	_barks.call("_process", 0.0)
	_check.call(_barks.shown_line() == "", "h5 npcs: si quien habla desaparece, su globo también")

func _scares() -> void:
	_crew().members[0].die(Vector3(0, 2, 0), false)
	await _frames(2)
	var bodies := _tree.root.find_children("Ragdoll*", "Node3D", true, false)
	_check.call(bodies.any(func(body): return body.find_child("StreetClothes", true, false) != null),
		"h5 npcs: el cuerpo abatido conserva la ropa")
	var crew = _crew()
	_signals.shots_fired.emit(crew.at + Vector3(0, 1, 0), 0)
	_check.call(crew.members[0].get_state() == "flee" and crew.members[1].get_state() == "flee" and not crew.members[0].posed,
		"h5 npcs: un disparo cercano los hace huir del puesto")
	await _frames(20)
	_check.call(crew.members[0].velocity.length() > 2.0, "h5 npcs: al huir corren como cualquier peatón")
	await _regroup()
	crew = _crew()
	_signals.explosion.emit(crew.at, 4.0, 0.0)
	_check.call(crew.members[0].get_state() == "flee", "h5 npcs: una explosión también")
	await _regroup()
	crew = _crew()
	crew.members[0].knock_down(Vector3.ZERO, false)
	_check.call(crew.members[0].is_downed() and crew.members[1].get_state() == "flee", "h5 npcs: ver un atropello espanta a la pareja")
	await _regroup()
	crew = _crew()
	_drive(crew.at + Vector3(0, 0, 9), Vector3(0, 0, 18))
	var calm: bool = crew.members[0].posed
	_drive(crew.at + Vector3(0, 0, -6), Vector3(0, 0, 18))
	_check.call(calm and not crew.members[0].posed, "h5 npcs: solo se apartan del coche que se les viene encima")
