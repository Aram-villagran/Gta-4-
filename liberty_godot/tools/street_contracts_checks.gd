extends Node
## Verificación determinista de contratos callejeros y encuentros dinámicos:
## destinos en acera transitable sobre la rejilla real, las cuatro clases con
## reglas distintas y, en el distrito cargado, el recorrido completo del jugador
## (quiosco, E, destino, cobro, abandono, muerte). Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const Solver := preload("res://scripts/world/street_contract_solver.gd")
const Encounters := preload("res://scripts/world/dynamic_encounter_solver.gd")
const Director := preload("res://scripts/world/contract_session_director.gd")
const ContractsLive := preload("res://tools/street_contracts_live.gd")
const EncountersLive := preload("res://tools/street_encounters_live.gd")
# Ruta y no preload: compilarlo antes de los autoloads rompe el arranque.
const FURNITURE_PATH := "res://scripts/world/block_furniture.gd"
const STORE_PATH := "res://scripts/world/store_247.gd"
const ROADS_PATH := "res://scripts/world/road_graph.gd"
const Kind := Solver.ContractKind
const State := Director.SessionState
const ROLLS := 100
const HALF_STREET := CityConfig.STREET_WIDTH * 0.5
const STEP_S := 0.1

var _check: Callable = Callable()
## Mitades en vivo pendientes, en orden.
var _live: Array[ContractsLive] = []
var _tables_done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_check = check_cb
	_live = [ContractsLive.new(tree, district, check_cb), EncountersLive.new(tree, district, check_cb)]


func finished() -> bool:
	return _tables_done and _live.is_empty()


func advance(_delta: float) -> void:
	if _tables_done:
		_live[0].advance()
		if _live[0].done:
			_live.pop_front()
		return
	_tables_done = true
	_check_blocks()
	_check_offers()
	_check_routes()
	_check_payout()
	_check_economy()
	_check_encounter_rules()
	_check_encounter_anchors()
	_check_vehicle_delivery()
	_check_recovery_and_sprint()
	_check_patrol_and_timeout()


## Cada manzana que puede recibir un destino, contra solares y mobiliario.
func _check_blocks() -> void:
	var furniture: GDScript = load(FURNITURE_PATH)
	var dry := true
	var clear := true
	var total := 0
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			var block := Vector2i(col, row)
			if not Solver.is_open_block(block):
				continue
			total += 1
			var spot := Solver.yard_point(block)
			dry = dry and CityConfig.chunk_at(spot) == block and not CityConfig.over_water(spot, 1.0) \
				and not CityConfig.on_street(spot, HALF_STREET + 1.0) \
				and is_equal_approx(spot.y, CityConfig.SIDEWALK_HEIGHT)
			clear = clear and _clear_of_lots(block, spot) \
				and _clear_of_pieces(furniture.call("pieces", col, row), spot)
	_check.call(dry and total > 350,
		"contratos: el punto de cada manzana libre cae en su acera, ni calzada ni agua (%d)" % total)
	_check.call(clear, "contratos: ningún punto toca un edificio ni un mueble de la acera")


func _clear_of_lots(block: Vector2i, spot: Vector3) -> bool:
	var local := spot - CityConfig.block_center(block.x, block.y)
	for lot in Building.LOT_OFFSETS.size():
		var plan := Building.footprint(block.x, block.y, lot)
		var gap := (local - Building.LOT_OFFSETS[lot]).abs()
		if gap.x < plan.x * 0.5 + 1.5 and gap.z < plan.y * 0.5 + 1.5:
			return false
	return true


func _clear_of_pieces(pieces: Array[Dictionary], spot: Vector3) -> bool:
	for piece in pieces:
		var gap := ((piece["pos"] as Vector3) - spot).abs()
		var half: Vector3 = (piece["size"] as Vector3) * 0.5
		if gap.x < half.x + 1.5 and gap.z < half.z + 1.5:
			return false
	return true


func _offer(board: int, roll: int) -> Dictionary:
	return Solver.generate_contract(CityConfig.NEIGHBORHOODS[board],
		Solver.yard_point(Solver.BOARD_BLOCKS[board]), roll)


## Las cien semillas de los cuatro quioscos: clases, distancias y paradas.
func _check_offers() -> void:
	var kinds := {}
	var valid := true
	var far := true
	var patrol := true
	var recovery := true
	for board in Solver.BOARD_BLOCKS.size():
		var home := Solver.yard_point(Solver.BOARD_BLOCKS[board])
		valid = valid and CityConfig.neighborhood_at(home) == CityConfig.NEIGHBORHOODS[board]
		for roll in ROLLS:
			var offer := _offer(board, roll)
			var stops: Array[Vector3] = offer["stops"]
			kinds[offer["kind"]] = true
			for stop in stops:
				valid = valid and (stop == home or Solver.is_open_block(CityConfig.chunk_at(stop)))
			if offer["kind"] == Kind.DISTRICT_PATROL_ESCORT:
				patrol = patrol and stops.size() == 3 and _same_district(stops, home)
				continue
			far = far and absf(stops[0].x - home.x) >= 300.0 and absf(stops[0].z - home.z) >= 100.0
			recovery = recovery and (offer["kind"] != Kind.STREET_RECOVERY \
				or (stops.size() == 2 and stops[1] == home))
	_check.call(valid, "contratos: cada quiosco está en su barrio y todas sus paradas en tierra firme")
	_check.call(kinds.size() == 4, "contratos: los quioscos ofrecen las cuatro clases (%s)" % [kinds.keys()])
	_check.call(far, "contratos: los destinos quedan a 6 columnas y 2 filas o más del origen")
	_check.call(patrol, "contratos: la patrulla son tres controles distintos del mismo barrio")
	_check.call(recovery, "contratos: la recuperación va a por la caja y vuelve al quiosco")


func _same_district(stops: Array[Vector3], home: Vector3) -> bool:
	var seen := {}
	for stop in stops:
		seen[stop] = true
		if CityConfig.neighborhood_at(stop) != CityConfig.neighborhood_at(home):
			return false
	return seen.size() == stops.size()


## Se llega por calles secas, y el tiempo par exige una media de ciudad posible.
func _check_routes() -> void:
	var roads: GDScript = load(ROADS_PATH)
	var reachable := true
	var fastest := 0.0
	for board in Solver.BOARD_BLOCKS.size():
		for roll in range(0, ROLLS, 7):
			var offer := _offer(board, roll)
			var from := Solver.yard_point(Solver.BOARD_BLOCKS[board])
			var meters := 0.0
			for stop: Vector3 in offer["stops"]:
				var route: PackedVector3Array = roads.call("route", from, stop)
				var at := from
				for corner in route:
					meters += Vector2(corner.x - at.x, corner.z - at.z).length()
					at = corner
				var last := Vector2(stop.x - at.x, stop.z - at.z).length()
				meters += last
				reachable = reachable and last <= CityConfig.PITCH
				from = stop
			fastest = maxf(fastest, meters / float(offer["par_time_s"]))
	_check.call(reachable, "contratos: hay ruta por la red de calles hasta cada parada")
	_check.call(fastest <= 14.0,
		"contratos: el tiempo par no pide más de 50 km/h de media (%.0f)" % (fastest * 3.6))


func _check_payout() -> void:
	var clean := Solver.compute_contract_payout(1000, &"centro", 50.0, 60.0, 1.0, 0)
	var chased := Solver.compute_contract_payout(1000, &"centro", 50.0, 60.0, 1.0, 2)
	var slow := Solver.compute_contract_payout(1000, &"centro", 5.0, 60.0, 1.0, 0)
	var dented := Solver.compute_contract_payout(1000, &"centro", 50.0, 60.0, 0.4, 0)
	_check.call(clean > chased and clean > slow and clean > dented,
		"contratos: rapidez, coche entero y discreción pagan más (%d, %d, %d, %d)" % [
			clean, chased, slow, dented])
	_check.call(Solver.compute_contract_payout(1000, &"industrial", NAN, INF, NAN, 0) == 1140,
		"contratos: NAN e INF no contaminan el pago")


## Robar el 24/7 cuesta dos estrellas: una E sin riesgo no puede pagar lo mismo.
func _check_economy() -> void:
	var hauls: Array = load(STORE_PATH).HAULS
	var favour := 0
	var job := 0
	for zone in CityConfig.NEIGHBORHOODS.size():
		for roll in ROLLS:
			job = maxi(job, _offer(zone, roll)["base_payout"])
			favour = maxi(favour, Encounters.evaluate_encounter(CityConfig.NEIGHBORHOODS[zone],
				Vector3.UP, 75.0, 180.0, 0, false, roll)["reward"])
	_check.call(favour * 2 < hauls.min() and job < hauls.max(),
		"economía: ni un encuentro ($%d) ni la base de un contrato ($%d) superan al robo" % [favour, job])


func _check_encounter_rules() -> void:
	_check.call(Encounters.can_trigger_encounter(75.0, 180.0, 1, false) \
		and not Encounters.can_trigger_encounter(75.0, 180.0, 2, false) \
		and not Encounters.can_trigger_encounter(75.0, 180.0, 0, true) \
		and not Encounters.can_trigger_encounter(74.0, 180.0, 0, false) \
		and not Encounters.can_trigger_encounter(75.0, 179.0, 0, false),
		"encuentros: persecución, contrato, 75 s y 180 m bloquean por separado")
	var kinds := {}
	for zone in CityConfig.NEIGHBORHOODS:
		for roll in ROLLS:
			kinds[Encounters.pick_encounter_kind(zone, roll)] = true
	_check.call(kinds.size() == 4 and not kinds.has(Encounters.EncounterKind.NONE),
		"encuentros: el reparto por barrios da los cuatro tipos")


func _check_encounter_anchors() -> void:
	var good := true
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if CityConfig.is_harbor(col, row):
				continue
			var at := CityConfig.block_center(col, row) + Vector3(24.0, 0.9, 20.0)
			var spot := Encounters.compute_encounter_anchor(at, col + row)
			good = good and spot.is_finite() and Solver.is_open_block(CityConfig.chunk_at(spot)) \
				and spot.distance_to(at) >= Encounters.MIN_SPAWN_M and spot.distance_to(at) < 180.0 \
				and Solver.sprint_contract(spot, 500, col)["stops"].size() == 1
	_check.call(good, "encuentros: desde cualquier manzana salen en una acera libre a 30-180 m, con meta")
	_check.call(not Encounters.evaluate_encounter(&"centro", Vector3(1500.0, 1.0, 0.0),
		100.0, 500.0, 0, false, 3)["triggered"], "encuentros: fuera de la ciudad no sale ninguno")


func _session(kind: int, stops: Array[Vector3]) -> Director:
	var session := Director.new()
	add_child(session)
	session.start_contract({"kind": kind, "district": &"centro", "stops": stops,
		"par_time_s": 60.0, "base_payout": 1000})
	return session


func _check_vehicle_delivery() -> void:
	var goal: Array[Vector3] = [Vector3(500.0, 0.0, 0.0)]
	var clean := _session(Kind.CLEAN_VEHICLE_DELIVERY, goal)
	_check.call(clean.step_contract(STEP_S, goal[0], false, 1.0, 0) == State.ACTIVE \
		and clean.step_contract(STEP_S, goal[0], true, 1.0, 0) == State.COMPLETED,
		"entrega de vehículo: a pie no vale, al volante sí")
	var dented := _session(Kind.CLEAN_VEHICLE_DELIVERY, goal)
	dented.step_contract(STEP_S * 2.0, goal[0], true, 0.5, 0)
	_check.call(dented.last_payout > 0 and dented.last_payout < clean.last_payout * 0.8,
		"entrega de vehículo: el coche a la mitad cobra menos (%d de %d)" % [
			dented.last_payout, clean.last_payout])
	var wreck := _session(Kind.CLEAN_VEHICLE_DELIVERY, goal)
	var courier := _session(Kind.TIMED_COURIER, goal)
	_check.call(wreck.step_contract(STEP_S, Vector3.ZERO, true, 0.0, 0) == State.FAILED \
		and wreck.last_fail_reason == &"vehicle_wrecked" \
		and courier.step_contract(STEP_S, Vector3.ZERO, true, 0.0, 0) == State.ACTIVE,
		"entrega de vehículo: destrozarlo la pierde, y a la mensajería no le afecta")


func _check_recovery_and_sprint() -> void:
	var trip: Array[Vector3] = [Vector3(500.0, 0.0, 0.0), Vector3.ZERO]
	var recovery := _session(Kind.STREET_RECOVERY, trip)
	recovery.step_contract(STEP_S, trip[0], true, 1.0, 0)
	recovery.step_contract(STEP_S, trip[0] + Vector3(5.0, 0.0, 0.0), false, 1.0, 0)
	var waiting := recovery.stop_index == 0
	recovery.step_contract(STEP_S, trip[0], false, 1.0, 0)
	_check.call(waiting and recovery.stop_index == 1 and recovery.state == State.ACTIVE \
		and recovery.step_contract(STEP_S, trip[1], true, 1.0, 0) == State.COMPLETED,
		"recuperación: la caja se coge a pie y de cerca, y se cobra al devolverla")
	var goal: Array[Vector3] = [Vector3(100.0, 0.0, 0.0)]
	var sprint := _session(Kind.STREET_SPRINT, goal)
	_check.call(sprint.step_contract(STEP_S, Vector3.ZERO, true, 1.0, 0) == State.FAILED \
		and sprint.last_fail_reason == &"used_vehicle", "sprint: subirse a un coche lo pierde")


func _check_patrol_and_timeout() -> void:
	var loop: Array[Vector3] = [Vector3(100.0, 0.0, 0.0), Vector3(200.0, 0.0, 0.0), Vector3(300.0, 0.0, 0.0)]
	var patrol := _session(Kind.DISTRICT_PATROL_ESCORT, loop)
	patrol.step_contract(STEP_S, loop[2], true, 1.0, 0)
	var ordered := patrol.stop_index == 0
	for stop in loop:
		ordered = ordered and patrol.state == State.ACTIVE
		patrol.step_contract(STEP_S, stop, true, 1.0, 0)
	_check.call(ordered and patrol.state == State.COMPLETED,
		"patrulla: solo cobra tras pasar los tres controles en orden")
	var late := _session(Kind.TIMED_COURIER, loop)
	_check.call(late.step_contract(61.0, Vector3.ZERO, false, 1.0, 0) == State.FAILED \
		and late.last_fail_reason == &"timeout" and late.last_payout == 0 \
		and late.step_contract(STEP_S, loop[0], false, 1.0, 0) == State.FAILED,
		"mensajería: agotado el tiempo se pierde y llegar tarde no paga")
