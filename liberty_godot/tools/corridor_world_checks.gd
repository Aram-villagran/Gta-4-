extends SceneTree
## Sistemas del mundo sobre el corredor: economía por sector, sitios sobre banqueta,
## contratos y contactos, agua, guardado y acceso de The Triangle. Sin ventana.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const Prices := preload("res://scripts/world/mx_district_economy.gd")
const Finish := preload("res://scripts/world/district_economy.gd")
const PoiTable := preload("res://scripts/world/city_poi_table.gd")
const Contracts := preload("res://scripts/world/street_contract_solver.gd")
const Contacts := preload("res://scripts/world/contact_arc_solver.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")

var _failures := 0
var _frame := 0
var _live: Node = null


func _initialize() -> void:
	_economy()
	_sites()
	_contracts()
	_contacts()


## Lo que nombra autoloads se carga aquí: en _initialize todavía no existen.
func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_race(load("res://scripts/world/street_race.gd").TRACK)
		_live = load("res://tools/corridor_world_live.gd").new()
		_live.check = _check
		root.add_child(_live)
	if _live.done:
		print("RESULTADO: %d fallos" % _failures)
		quit(mini(_failures, 1))
	return false


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FALLO: ", text)


## Un punto del centro de cada sector, en el orden de CorridorMap.Sector.
func _economy() -> void:
	var spots: Array[Vector3] = [Vector3(0, 0, 5440), Vector3(0, 0, 500),
		Vector3(0, 0, -3500), Vector3(0, 0, -5800)]
	_check(CityConfig.NEIGHBORHOODS.size() == 4, "hay cuatro sectores")
	for i in spots.size():
		var id: StringName = CityConfig.neighborhood_at(spots[i])
		_check(id == CityConfig.NEIGHBORHOODS[i], "sector %d mal ubicado: %s" % [i, id])
		_check(Prices.FACTOR.has(id), "sin FACTOR: %s" % id)
		_check(Finish.FINISH.has(id), "sin FINISH: %s" % id)
	_check(Prices.price_at(100, spots[3]) > Prices.price_at(100, spots[0]),
		"El Paso es más caro que Chihuahua")
	_check(Prices.price_at(100, spots[2], Prices.WORKSHOP) < Prices.price_at(100, spots[2]),
		"el taller de Juárez sale barato")


## Sobre banqueta o lote de una manzana libre y fuera de la calzada.
func _on_block(at: Vector3) -> bool:
	for block: Dictionary in Blocks.all():
		if (block["curb"] as Rect2).has_point(Vector2(at.x, at.z)):
			return not block["reserved"]
	return false


func _sites() -> void:
	var sectors := {}
	for entry: Dictionary in PoiTable.entries():
		var at: Vector3 = entry["position"]
		sectors[Map.sector_at(at.z)] = true
		_check(not CityConfig.on_street(at, 0.0), "%s en la calzada: %s" % [entry["kind"], at])
		if Map.sector_at(at.z) != Map.Sector.CARRETERA:
			_check(_on_block(at) and is_equal_approx(at.y, Map.CURB), "%s fuera de banqueta: %s" % [entry["kind"], at])
	_check(sectors.size() == 4, "hay locales en los cuatro sectores")


func _race(track: Array) -> void:
	for i in track.size():
		var next: Vector3 = track[(i + 1) % track.size()]
		_check(CityConfig.on_street(track[i], 0.0)
			and CityConfig.on_street((track[i] + next) * 0.5, 0.0), "tramo %d de carrera sin calle" % i)


func _contracts() -> void:
	var boards := Contracts.board_spots()
	_check(boards.size() == 4 and Contracts.spots().size() > 150, "faltan paradas de contrato")
	for i in boards.size():
		_check(Map.sector_at(boards[i].z) == i, "tablón %d en otro sector: %s" % [i, boards[i]])
		for roll in range(0, 100, 7):
			var offer := Contracts.generate_contract(CityConfig.NEIGHBORHOODS[i], boards[i], roll)
			_check(not offer["stops"].is_empty() and offer["par_time_s"] < 900.0,
				"contrato sin paradas o eterno: %d/%d" % [i, roll])
		_check(not Contracts.sprint_contract(boards[i], 50, i)["stops"].is_empty(), "reto sin meta %d" % i)
	for spot: Vector3 in Contracts.spots():
		_check(not CityConfig.on_street(spot, 0.0) and not CityConfig.over_water(spot),
			"parada en la calle o el agua: %s" % spot)


func _contacts() -> void:
	for id: StringName in Contacts.CONTACTS:
		var info: Dictionary = Contacts.CONTACTS[id]
		_check(_on_block(info["stand"]), "%s fuera de banqueta" % id)
		_check(CityConfig.on_street(info["bay"], 0.0), "%s sin carril para el prestado" % id)
		for mission: Dictionary in Contacts.MISSIONS[id]:
			for step: Dictionary in mission["steps"]:
				for stop: Array in step.get("stops", []):
					var at: Vector3 = Contacts.place(stop)
					var ok := CityConfig.over_water(at) if step.get("mode", 0) == Contacts.Mode.SWIM \
						else CityConfig.on_street(at, 0.0) or _on_block(at)
					_check(ok, "%s: parada fuera de sitio %s" % [id, stop])
