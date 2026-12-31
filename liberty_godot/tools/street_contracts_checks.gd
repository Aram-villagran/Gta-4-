extends Node
## Verificación determinista de contratos callejeros y encuentros dinámicos:
## destinos en acera transitable sobre la rejilla real, las cuatro clases con
## reglas distintas y, en el distrito cargado, el recorrido completo del jugador
## (quiosco, E, destino, cobro, abandono, muerte). Va al final de slice2_smoke.gd.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Solver := preload("res://scripts/world/street_contract_solver.gd")
const Encounters := preload("res://scripts/world/dynamic_encounter_solver.gd")
const Director := preload("res://scripts/world/contract_session_director.gd")
const ContractsLive := preload("res://tools/street_contracts_live.gd")
const EncountersLive := preload("res://tools/street_encounters_live.gd")
# Ruta y no preload: compilarlo antes de los autoloads rompe el arranque.
const STORE_PATH := "res://scripts/world/store_247.gd"
const ROADS_PATH := "res://scripts/world/road_graph.gd"
const Kind := Solver.ContractKind
const State := Director.SessionState
const ROLLS := 100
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
	_check_offers()
	_check_routes()
	_check_payout()
	_check_economy()
	_check_encounter_rules()
	_check_encounter_anchors()
	_check_vehicle_delivery()
	_check_recovery_and_sprint()
	_check_patrol_and_timeout()


func _offer(board: int, roll: int) -> Dictionary:
	return Solver.generate_contract(CityConfig.NEIGHBORHOODS[board],
		Solver.board_spots()[board], roll)


## Las cien semillas de los cuatro quioscos: clases, distancias y paradas.
func _check_offers() -> void:
	var kinds := {}
	var valid := true
	var far := true
	var patrol := true
	var recovery := true
	for board in Solver.board_spots().size():
		var home := Solver.board_spots()[board]
		valid = valid and CityConfig.neighborhood_at(home) == CityConfig.NEIGHBORHOODS[board]
		for roll in ROLLS:
			var offer := _offer(board, roll)
			var stops: Array[Vector3] = offer["stops"]
			kinds[offer["kind"]] = true
			for stop in stops:
				valid = valid and (stop == home or stop in Solver.spots())
			if offer["kind"] == Kind.DISTRICT_PATROL_ESCORT:
				patrol = patrol and stops.size() == 3 and _same_district(stops, home)
				continue
			var gap := stops[0].distance_to(home)
			far = far and gap >= Solver.DELIVERY_RANGE.x and gap <= Solver.DELIVERY_RANGE.y
			recovery = recovery and (offer["kind"] != Kind.STREET_RECOVERY \
				or (stops.size() == 2 and stops[1] == home))
	_check.call(valid, "contratos: cada quiosco está en su barrio y todas sus paradas en tierra firme")
	_check.call(kinds.size() == 4, "contratos: los quioscos ofrecen las cuatro clases (%s)" % [kinds.keys()])
	_check.call(far, "contratos: los destinos quedan entre 500 y 2500 m del origen")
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
	for board in Solver.board_spots().size():
		for roll in range(0, ROLLS, 7):
			var offer := _offer(board, roll)
			var from := Solver.board_spots()[board]
			var meters := 0.0
			for stop: Vector3 in offer["stops"]:
				var route: PackedVector3Array = roads.call("route", from, stop)
				var at := from
				for corner in route:
					meters += Vector2(corner.x - at.x, corner.z - at.z).length()
					at = corner
				var last := Vector2(stop.x - at.x, stop.z - at.z).length()
				meters += last
				reachable = reachable and last <= CityConfig.CELL
				from = stop
			fastest = maxf(fastest, meters / float(offer["par_time_s"]))
	_check.call(reachable, "contratos: hay ruta por la red de calles hasta cada parada")
	_check.call(fastest <= 14.0,
		"contratos: el tiempo par no pide más de 50 km/h de media (%.0f)" % (fastest * 3.6))


func _check_payout() -> void:
	var clean := Solver.compute_contract_payout(1000, &"chihuahua", 50.0, 60.0, 1.0, 0)
	var chased := Solver.compute_contract_payout(1000, &"chihuahua", 50.0, 60.0, 1.0, 2)
	var slow := Solver.compute_contract_payout(1000, &"chihuahua", 5.0, 60.0, 1.0, 0)
	var dented := Solver.compute_contract_payout(1000, &"chihuahua", 50.0, 60.0, 0.4, 0)
	_check.call(clean > chased and clean > slow and clean > dented,
		"contratos: rapidez, coche entero y discreción pagan más (%d, %d, %d, %d)" % [
			clean, chased, slow, dented])
	_check.call(Solver.compute_contract_payout(1000, &"carretera", NAN, INF, NAN, 0) == 1140,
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
	var found := 0
	for home in Solver.spots():
		var at := home + Vector3(6.0, 0.9, 0.0)
		var spot := Encounters.compute_encounter_anchor(at, int(home.x + home.z))
		if not spot.is_finite():
			continue
		found += 1
		good = good and spot in Solver.spots() and spot.distance_to(at) >= Encounters.MIN_SPAWN_M \
			and spot.distance_to(at) < 180.0
	_check.call(good and found > 0, "encuentros: salen en una parada libre a 30-180 m (%d)" % found)
	_check.call(not Encounters.evaluate_encounter(&"chihuahua", Vector3(5000.0, 1.0, 0.0),
		100.0, 500.0, 0, false, 3)["triggered"], "encuentros: fuera del mapa no sale ninguno")


func _session(kind: int, stops: Array[Vector3]) -> Director:
	var session := Director.new()
	add_child(session)
	session.start_contract({"kind": kind, "district": &"chihuahua", "stops": stops,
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
