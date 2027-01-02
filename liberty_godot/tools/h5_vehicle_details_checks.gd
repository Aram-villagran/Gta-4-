extends Node
## Hito 5: luces de señal, humo de cofre y radio, con coches, teclas e IA de verdad. El
## escenario y el seguimiento de los giros están en h5_vehicle_stage.gd.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const Signals := preload("res://scripts/vehicle/vehicle_signal_lights.gd")
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
## Aparcado junto al cruce, y lo bastante lejos para que la burbuja congele al cuarto coche.
const SEAT := Vector3(28.0, Stage.CAR_Y, 28.0)
const FAR_SEAT := Vector3(28.0, Stage.CAR_Y, 70.0)

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _stage: Stage = null
var _player: CharacterBody3D = null
var _car: VehicleBody3D = null
var _own: VehicleBody3D = null
var _radio: Node = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[H5V] Luces de señal, humo de cofre y radio")
	_player = _tree.get_first_node_in_group(&"player")
	while _player.is_boarding() or _player.is_dead():
		await _tree.physics_frame
	var home := _player.global_position
	var bank: Node = _tree.root.get_node(^"GlobalMoney")
	var money: int = bank.money
	var traffic := TrafficFreeze.new()
	traffic.freeze(_tree)
	_stage = Stage.new(_tree)
	_player.velocity = Vector3.ZERO
	_player.global_position = _stage.center + SEAT + Vector3(-3.0, 0.5, 0.0)
	_radio = _tree.get_first_node_in_group(&"car_radio")
	_car = _stage.spawn(_stage.center + SEAT)
	_own = _stage.place(load(OWN_SCENE).instantiate(), _stage.center + SEAT + Vector3(8.0, 0.0, 0.0))
	_own.controlled = true  # obedece a las mismas teclas que el del jugador
	await _wait(20)
	_district._enter_vehicle(_car)
	for step: Callable in [_turns, _stations, _pedals, _leave_and_return, _hood_smoke, _blow_up]:
		await step.call()
	_stage.clear()
	_player._respawn()
	_player.velocity = Vector3.ZERO
	_player.global_position = home
	_radio._station = 0  # la que había al empezar
	bank.money = money
	_tree.root.get_node(^"WantedManager").clear_wanted()
	traffic.thaw()
	_done = true


func _wait(ticks: int) -> void:
	for _i in ticks:
		await _tree.physics_frame


func _turns() -> void:
	_check.call(not _radio.is_sounding(), "radio: callada mientras el jugador sube")
	var flicker := false
	var pair: Array[RefCounted] = [Stage.lights(_car), Stage.lights(_own)]
	var cases := [["izquierda", 28.0, Stage.LEFT], ["derecha", 28.0, Stage.RIGHT],
		["recto", 28.0, Stage.NONE], ["congelado", 26.0, Stage.RIGHT]]
	for case in cases:  # de uno en uno: usan el mismo cruce
		_car.global_position = _stage.center + (FAR_SEAT if case[0] == "congelado" else SEAT)
		await _wait(90)
		_stage.approach(case[0], case[1], case[2])
		for _i in 1500:
			await _tree.physics_frame
			for lights in pair:
				flicker = flicker or lights.braking or lights.reversing
			if _stage.follow():
				break
		if case[0] != "congelado":
			_stage.runs[-1]["car"].process_mode = Node.PROCESS_MODE_DISABLED
			_stage.runs[-1]["car"].visible = false
	_car.global_position = _stage.center + SEAT
	_check.call(not flicker, "luces: al ralentí ni el freno ni la reversa se encienden")
	for run in _stage.runs:
		print("  %s: aviso a %.1f m, giro de %.2f rad" % [run["label"], run["warned"], run["turned"]])
		_check.call(_stage.turned_as_planned(run), "tráfico (%s): gira hacia donde decidió" % run["label"])
		_check.call(_stage.warned_well(run), "tráfico (%s): avisa a tiempo y de su lado" % run["label"])
	_check.call(_stage.runs[3]["frozen"], "tráfico: el cuarto coche iba congelado en la burbuja")
	var car: VehicleBody3D = _stage.runs[3]["car"]
	car.set_meta(&"force_rigid", true)  # ya se alejaba: que no lo congele la burbuja
	await _wait(5)
	var fleet := _tree.get_first_node_in_group(&"traffic_fleet")
	fleet.set_process(false)  # reescribe gap a 20 Hz y borraba el coche parado delante
	car.route.gap = 3.0  # otro coche parado justo delante
	await _wait(12)  # la IA reparte sus ticks: 3 cuadros no siempre le tocan
	fleet.set_process(true)
	var stopping: bool = Stage.lights(car).braking
	car.set_physics_process(false)  # lo que hace SimDirector a más de 80 m
	await _wait(2)
	_check.call(stopping and not Stage.lights(car).braking, "tráfico: frena con luz y lejos se apaga")
	for run in _stage.runs:
		run["car"].queue_free()


func _stations() -> void:
	var names := {}
	var songs := {}
	var good := true
	for i in _radio.STATIONS.size():
		good = good and _radio.is_sounding() and _radio._player.stream.get_length() > 10.0 \
			and _district.hud._speed.text.contains(_radio.current_name())
		names[_radio.current_name()] = true
		songs[hash(_radio._player.stream.data)] = true
		Stage.key(KEY_N, true)
		Stage.key(KEY_N, false)
		await _wait(15)
		good = good and _district.hud._prompt.text.contains(_radio.current_name())
	print("  emisoras %s, generadas en %s ms" % [names.keys(), _radio.bake_ms])
	_check.call(good and names.size() >= 3 and songs.size() == names.size(),
		"radio: con N se recorren tres emisoras distintas, suenan y se anuncian")
	_check.call(_radio.current_name() == _radio.OFF_NAME and not _radio.is_sounding(),
		"radio: la última posición la apaga")
	_radio.cycle(-1)


func _pedals() -> void:
	var pair: Array[RefCounted] = [Stage.lights(_car), Stage.lights(_own)]
	Stage.key(KEY_W, true)
	await _wait(60)
	_check.call(pair.all(func(l): return not l.braking and not l.reversing), "luces: acelerando, apagadas")
	Stage.key(KEY_W, false)
	Stage.key(KEY_S, true)
	await _wait(4)
	_check.call(pair.all(func(l): return l.braking and not l.reversing \
		and Stage.lamps(l).x == Signals.TAIL_BRAKE), "luces: con S, freno")
	var changes := [0, 0]
	var was := [false, false]
	var top := 0.0
	for _i in 720:
		await _tree.physics_frame
		top = maxf(top, _own.linear_velocity.z)
		for j in 2:
			var now: bool = pair[j].reversing and not pair[j].braking
			changes[j] += int(now != was[j])
			was[j] = now
	print("  reversa a %.1f m/s, cambios de luz %s" % [top, changes])
	_check.call(was == [true, true] and changes == [1, 1] and top > 7.7,
		"luces: reversa fija y sin freno hasta su tope de velocidad")
	Stage.key(KEY_S, false)
	Stage.key(KEY_SPACE, true)
	await _wait(120)
	Stage.key(KEY_SPACE, false)


func _leave_and_return() -> void:
	var station: String = _radio.current_name()
	var before: bool = _radio.is_sounding()
	_district._exit_vehicle()
	await _wait(80)
	_check.call(before and not _radio.is_sounding(), "radio: se calla al bajar")
	_check.call(_car.brake > 0.0 and not Stage.lights(_car).braking, "luces: aparcado y sin nadie, apagadas")
	_district._enter_vehicle(_car)
	await _wait(100)
	_check.call(_radio.is_sounding() and _radio.current_name() == station, "radio: al volver sigue la misma")


## Por etapas en el emisor que ya tenía el coche, y averiado pone las intermitentes.
func _hood_smoke() -> void:
	var health := _car.get_node(^"VehicleHealth")
	var smoke: GPUParticles3D = health._smoke_particles
	var seen: Array[float] = []
	for value: float in [90.0, 65.0, 45.0]:
		health.health = value
		await _wait(8)
		seen.append(smoke.amount_ratio * smoke.process_material.color.a if smoke.emitting else 0.0)
	print("  humo a 90, 65 y 45 de salud: %s" % [seen])
	_check.call(seen[0] == 0.0 and seen[1] > 0.0 and seen[2] > seen[1] * 2.0, "humo: ligero y luego intenso")
	_check.call(Stage.lights(_car).blink == Signals.Blink.HAZARD, "luces: averiado, intermitentes")
	health.repair()
	await _wait(8)
	_check.call(not smoke.emitting and Stage.lights(_car).blink == Stage.NONE, "humo: reparar lo quita todo")


## El jugador va dentro: el juego lo expulsa y lo mata, y la suite lo revive al limpiar.
func _blow_up() -> void:
	_own.queue_free()
	var before: bool = _radio.is_sounding()
	_car.get_node(^"VehicleHealth").take_damage(500.0)
	await _wait(5)
	_check.call(_car.get_node(^"VehicleHealth")._smoke_particles.amount_ratio == 1.0, "humo: a punto de explotar, denso")
	_car.get_node(^"VehicleHealth")._explode()
	await _wait(20)
	_check.call(before and _player.is_dead() and not _radio.is_sounding(), "radio: se calla al explotar el coche")
	_check.call(Stage.lights(_car).blink == Stage.NONE and not Stage.lights(_car).braking, "luces: chatarra, nada")
