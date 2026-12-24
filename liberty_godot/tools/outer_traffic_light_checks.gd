extends Node
## Verificación determinista de los semáforos exteriores sobre el distrito
## cargado: reparto del conjunto fijo, fases, prioridad de emergencias y un coche
## real que para en rojo, no se queda clavado y pasa en verde.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const LIGHTS_PATH := "res://scripts/world/outer_traffic_light_grid.gd"
## Radio en el que el director regula coches (80 m) más su distancia de frenado.
const REGULATED_REACH := 94.0
## Cruce de la prueba en marcha y tramo recto por el que llega el coche.
const CROSSING := Vector3(-150.0, 0.5, 25.0)
const APPROACH := 26.0
const CRUISE := 14.0
const STOP_TIMEOUT := 14.0
const GO_TIMEOUT := 10.0

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _step := 0
var _time := 0.0
var _traffic := TrafficFreeze.new()
var _grid: Node = null
var _player: Node3D = null
var _home := Transform3D.IDENTITY
var _car: Node3D = null
var _light: Node3D = null
var _registry: IntersectionApproachRegistry = null
var _blind_stop := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(delta: float) -> void:
	_time += delta
	match _step:
		0: _start()
		1: _drive_to_red()
		2: _wait_red()
		3: _wait_release()
		4: _wait_green()
		5: _finish()


func _next() -> void:
	_step += 1
	_time = 0.0


func _start() -> void:
	_traffic.freeze(_tree)
	_find_scene()
	_check.call(_grid != null and _player != null,
		"hito 4c: el distrito monta los semáforos exteriores")
	if _grid == null or _player == null:
		_step = 5
		return
	_check_pool()
	_check_coverage()
	_check_phases()
	_check_wave()
	_next()


func _find_scene() -> void:
	_player = _tree.get_first_node_in_group("player") as Node3D
	for node in _district.get_node("WorldSpawner").get_children():
		if node.get_script() != null and node.get_script().resource_path == LIGHTS_PATH:
			_grid = node


func _lights() -> Array:
	return _grid.get("_lights")


## Conjunto fijo, visible y plantado en la acera de cruces que no son del núcleo.
func _check_pool() -> void:
	var good := _lights().size() == 16
	var crossings := {}
	for light in _lights():
		var pole: Vector3 = light.global_position
		var block := CityConfig.chunk_at(pole)
		var local := pole - CityConfig.block_center(block.x, block.y)
		crossings[light.call("crossing")] = true
		good = good and light.is_in_group("traffic_lights") and light.is_visible_in_tree() \
			and maxf(absf(local.x), absf(local.z)) < CityConfig.BLOCK_SIZE * 0.5 \
			and not CityConfig.is_core(block.x, block.y) and not CityConfig.is_harbor(block.x, block.y)
	_check.call(good and crossings.size() == 16,
		"hito 4c: 16 semáforos visibles, uno por cruce exterior y plantados en la acera")
	var fleet := _tree.get_first_node_in_group("traffic_fleet")
	_check.call(_lights()[0].get("_preemption_registry") == fleet.call("approach_registry"),
		"hito 4c: los semáforos exteriores comparten la prioridad de emergencias de la flota")


## Vaya donde vaya el jugador, todo cruce que el director pueda regular tiene su
## semáforo; se mudan los mismos nodos, no se crea ninguno.
func _check_coverage() -> void:
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var sites: PackedVector3Array = _grid.get("_sites")
	var served: PackedByteArray = _grid.get("_served")
	var missing := 0
	var most := 0
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1, 3):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1, 3):
			var focus := CityConfig.block_center(col, row) + Vector3(9.0, 0.5, -6.0)
			var moves := 0
			while _grid.call("_relocate_farthest", focus) and moves < 100:
				moves += 1
			most = maxi(most, moves)
			served = _grid.get("_served")
			for i in sites.size():
				missing += int(served[i] == 0 and sites[i].distance_to(focus) <= REGULATED_REACH)
	_check.call(missing == 0 and most <= 16,
		"hito 4c: ningún cruce regulable se queda sin semáforo (%d sin cubrir, %d mudanzas)" % [missing, most])
	_check.call(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes,
		"hito 4c: las mudanzas no crean ni destruyen nodos")
	_grid.set("_focus", Vector3.INF)


## Un ciclo entero: siempre un solo eje abierto y la lente encendida dice lo
## mismo que la regla que detiene a los coches. Luego, una emergencia.
func _check_phases() -> void:
	var light: Node3D = _lights()[0]
	_isolate(light)
	var one_axis := true
	var honest := true
	for tick in 96:
		_set_cycle(light, tick * 0.25)
		var red_z: bool = light.call("is_red_for", Vector3.BACK)
		var red_x: bool = light.call("is_red_for", Vector3.RIGHT)
		one_axis = one_axis and red_z != red_x
		honest = honest and red_z == (light.get("_shown_lens") == 0) and red_x == (light.get("_shown_cross") == 0)
	_check.call(one_axis, "hito 4c: la onda verde nunca abre los dos ejes a la vez")
	_check.call(honest, "hito 4c: las lentes de cada eje dicen lo mismo que la regla que para a los coches")
	var registry: IntersectionApproachRegistry = light.get("_preemption_registry")
	registry.request_preemption(IntersectionApproachRegistry.Axis.EAST_WEST)
	light.call("_apply_lens_phase")
	var all_red: bool = light.call("is_red_for", Vector3.BACK) and light.call("is_red_for", Vector3.RIGHT) \
		and light.get("_shown_lens") == 0 and light.get("_shown_cross") == 0
	registry.step(0.6)
	light.call("_apply_lens_phase")
	_check.call(all_red and light.get("_shown_lens") == 0 and light.get("_shown_cross") == 2,
		"hito 4c: una emergencia pone todo en rojo y luego abre solo su calle")
	_restore(light)


## Registro propio y sin patrullas: la prueba no depende de una sirena ajena.
func _isolate(light: Node3D) -> void:
	_registry = light.get("_preemption_registry")
	light.call("bind_preemption_registry", IntersectionApproachRegistry.new(0.5))


## Devuelve el registro de la flota y la hora común a todos los semáforos.
func _restore(light: Node3D) -> void:
	light.call("bind_preemption_registry", _registry)
	var other: Node3D = _lights()[1] if light == _lights()[0] else _lights()[0]
	light.get("_sim_clock").now_sec = other.get("_sim_clock").now_sec


func _check_wave() -> void:
	var light: Node3D = _lights()[0]
	var sites: PackedVector3Array = _grid.get("_sites")
	var south := sites.find(sites[0] + Vector3(0.0, 0.0, CityConfig.PITCH))
	_grid.call("_move", 0, 0)
	var first := float(light.get("_phase_offset"))
	_grid.call("_move", 0, south)
	_check.call(is_equal_approx(first - float(light.get("_phase_offset")), CityConfig.PITCH / 11.0),
		"hito 4c: el cruce siguiente abre cuando llega el coche del anterior (onda verde)")


func _set_cycle(light: Node3D, second: float) -> void:
	light.get("_sim_clock").now_sec = second - float(light.get("_phase_offset"))
	light.call("_apply_lens_phase")


## Jugador junto al cruce y un coche de verdad que llega con su calle en rojo.
func _drive_to_red() -> void:
	_take_crossing(Vector3(12.0, 1.0, -12.0))
	_check.call(_light != null, "hito 4c: el cruce del jugador tiene semáforo")
	if _light == null:
		_step = 5
		return
	_isolate(_light)
	_car = _spawn_car(APPROACH)
	_next()


## Lleva al jugador cerca del cruce y busca el semáforo que lo atiende.
func _take_crossing(player_offset: Vector3) -> void:
	_tree.root.get_node("WantedManager").call("clear_wanted")
	_home = _player.global_transform
	_player.global_position = CROSSING + player_offset
	for i in 40:  # un segundo escaso de revisiones por su vía normal
		_grid.call("_process", 1.0)
	for light in _lights():
		if light.call("crossing") == CROSSING:
			_light = light


## Coche que llega hacia el este desde `distance` metros antes del centro.
func _spawn_car(distance: float) -> Node3D:
	var car: Node3D = load(FACTORY_PATH).create("sedan")
	car.position = CROSSING + Vector3(-distance, 0.5, 0.0)
	car.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	_district.add_child(car)
	car.set("ai_target_speed", CRUISE)
	car.set("_target_waypoint", CROSSING + Vector3(CityConfig.PITCH, 0.0, 0.0))
	return car


func _ahead() -> float:
	return CROSSING.x - _car.global_position.x


func _wait_red() -> void:
	_blind_stop = _blind_stop or _car.get("_state") == "stop_at_intersection"
	# Rojo fijo mientras llega: la espera no depende de la fase que tocara.
	_set_cycle(_light, 1.0)
	var state := String(_tree.root.find_child("SimDirector", true, false).call("state_of", _car))
	var waiting := state == "WaitingAtTrafficLight" and _ahead() < 14.0
	if _time < STOP_TIMEOUT and not waiting:
		return
	_check.call(waiting and _ahead() > 8.0 and _light.get("_shown_cross") == 0,
		"hito 4c: en rojo el coche espera ante la línea (%s a %.1f m del centro)" % [state, _ahead()])
	# Se llevan el semáforo con el coche esperando: no puede quedarse clavado.
	_light.call("place", CROSSING + Vector3(0.0, 0.0, CityConfig.PITCH * 3.0), 1.0, 0.0)
	_next()


func _wait_release() -> void:
	if _time < 0.4:
		return
	_check.call(is_equal_approx(float(_car.get("ai_target_speed")), CRUISE),
		"hito 4c: si el semáforo se muda, el coche que esperaba recupera su velocidad")
	_light.call("place", CROSSING, 1.0, 0.0)
	_next()


func _wait_green() -> void:
	_blind_stop = _blind_stop or _car.get("_state") == "stop_at_intersection"
	_set_cycle(_light, 14.0)
	if _time < GO_TIMEOUT and _ahead() > -13.0:
		return
	_check.call(_ahead() <= -13.0 and not _blind_stop,
		"hito 4c: en verde cruza de largo, sin parada a ciegas (%.1f m tras el centro)" % -_ahead())
	_next()


func _finish() -> void:
	if _car != null:
		_car.free()
		_restore(_light)
		_player.global_transform = _home
	if _grid != null:
		_grid.set("_focus", Vector3.INF)
	_traffic.thaw()
	_done = true
