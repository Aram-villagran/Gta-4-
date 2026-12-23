extends Node
## Rebanada 13 (Fase 5B, bloque 4): grilla espacial, catálogo de modelos,
## consola de arranque, economía de distrito y gancho de silueta.
## Síncrona y determinista: crea, comprueba y libera sin dejar nodos vivos.

const SpatialGrid := preload("res://scripts/core/spatial_grid.gd")
const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")
const VehicleProfiles := preload("res://scripts/vehicle/vehicle_profiles.gd")
const DistrictEconomy := preload("res://scripts/world/district_economy.gd")

## La fábrica y la CLI se cargan en runtime: preload-ean autoloads que todavía
## no existirían cuando slice_registry compila esta rebanada.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const CLI_PATH := "res://scripts/vehicle/vehicle_cli.gd"

const CATALOG_IDS: Array[String] = [
	"aston_gt", "ls400", "corolla", "hatch_econ",
	"suv_family", "van_cargo", "super_exotic"]
## Perfiles heredados: masa actual y canónico al que se mapean.
const LEGACY_MASS := {
	"sedan": 1400.0, "suv": 2150.0, "sports": 1260.0,
	"truck": 4800.0, "tow": 2400.0}
const LEGACY_CANONICAL := {
	"sedan": "corolla", "suv": "suv_family", "sports": "super_exotic",
	"truck": "van_cargo", "tow": "van_cargo"}
const ALIASES := {
	"aston": "aston_gt", "aston_martin": "aston_gt", "lexus": "ls400",
	"corolla": "corolla", "hatch": "hatch_econ", "van": "van_cargo",
	"exotic": "super_exotic", "Aston Martin": "aston_gt", "SUV": "suv_family"}
## Rolls representativos por barrio: [roll, id canónico esperado].
const PICKS := {
	"centro": [[0.10, "hatch_econ"], [0.30, "corolla"], [0.60, "ls400"],
		[0.80, "aston_gt"], [0.87, "super_exotic"], [0.97, "van_cargo"]],
	"residencial": [[0.10, "hatch_econ"], [0.50, "suv_family"], [0.70, "ls400"], [0.92, "super_exotic"]],
	"industrial": [[0.05, "hatch_econ"], [0.25, "suv_family"], [0.65, "ls400"],
		[0.72, "van_cargo"]],
	"puerto": [[0.15, "corolla"], [0.25, "suv_family"], [0.69, "super_exotic"],
		[0.72, "van_cargo"]]}

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _wanted: Node = null
var _signals: Node = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_wanted = tree.root.get_node_or_null("WantedManager")
	_signals = tree.root.get_node_or_null("GlobalSignals")


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	_grid()
	_catalog()
	_profiles()
	_cli()
	_economy()
	_wanted_factor()
	_silhouette()
	_done = true


## [133] Grilla espacial: registro, celdas vecinas, etiquetas y radio cero.
func _grid() -> void:
	print("[133] 5B: grilla espacial O(1)")
	var grid := SpatialGrid.new()
	grid.register(1, Vector3.ZERO, &"car")
	grid.register(2, Vector3(10.0, 0.0, 0.0), &"ped")
	grid.register(3, Vector3(100.0, 0.0, 0.0), &"car")
	var near := grid.query_radius(Vector3.ZERO, 20.0)
	_check.call(near.size() == 2 and near.has(1) and near.has(2)
		and not near.has(3),
		"la consulta devuelve los ids cercanos sin falsos positivos")
	var cars := grid.query_radius(Vector3.ZERO, 20.0, &"car")
	_check.call(cars.size() == 1 and cars.has(1),
		"tag_filter descarta peatones y conserva coches")
	_check.call(grid.query_radius(Vector3.ZERO, 0.0).is_empty()
		and grid.query_radius(Vector3.ZERO, -5.0).is_empty(),
		"los radios 0 y negativo no devuelven nada")
	grid.update_pos(3, Vector3(2.0, 0.0, 0.0))
	_check.call(grid.query_radius(Vector3.ZERO, 20.0).has(3)
		and not grid.query_radius(Vector3(100.0, 0.0, 0.0), 20.0).has(3),
		"update_pos cambia de celda y retira el id anterior")
	grid.register(5, Vector3(31.0, 0.0, 0.0), &"car")
	grid.register(6, Vector3(33.0, 0.0, 0.0), &"car")
	var edge := grid.query_radius(Vector3(32.0, 0.0, 0.0), 1.0)
	_check.call(edge.has(5) and edge.has(6),
		"la consulta cruza celdas vecinas")
	grid.unregister(1)
	var after := grid.query_radius(Vector3.ZERO, 20.0)
	grid.clear()
	_check.call(not after.has(1) and grid.count() == 0
		and grid.cell_count() == 0
		and grid.query_radius(Vector3.ZERO, 100.0).is_empty(),
		"unregister y clear limpian ids, celdas y consultas")


## [134] Catálogo: ids canónicos, alias heredados y resolución segura.
func _catalog() -> void:
	print("[134] 5B: catálogo y alias de vehículos")
	_check.call(_catalog_ok(), "los ids canónicos y sus alias resuelven")
	_check.call(not VehicleCatalog.has("peugeot")
		and VehicleCatalog.resolve("peugeot") == "",
		"un id desconocido no resuelve a nada")


func _catalog_ok() -> bool:
	for id in CATALOG_IDS:
		if not VehicleCatalog.has(id) or VehicleCatalog.resolve(id) != id:
			return false
	for alias in ALIASES:
		if VehicleCatalog.resolve(String(alias)) != String(ALIASES[alias]):
			return false
	return true


## [135] Perfiles heredados y diferencias físicas reales entre modelos.
func _profiles() -> void:
	print("[135] 5B: perfiles heredados y diferencias reales")
	var legacy_ok := true
	for key in LEGACY_MASS:
		var profile: Dictionary = VehicleProfiles.profile_for(String(key))
		if profile.is_empty() or not is_equal_approx(
				float(profile.get("mass", 0.0)), float(LEGACY_MASS[key])) \
				or VehicleCatalog.resolve(String(key)) != LEGACY_CANONICAL[key]:
			legacy_ok = false
	_check.call(legacy_ok,
		"sedan/suv/sports/truck/tow conservan masa y canónico")
	var sedan: Dictionary = VehicleProfiles.profile_for("sedan")
	_check.call(not bool(sedan.get("awd", true))
		and (sedan.get("gears", []) as Array).size() == 6
		and bool(VehicleProfiles.profile_for("suv").get("awd", false)),
		"los perfiles heredados conservan marchas y tracción")
	var group_a: Array[String] = ["aston_gt", "ls400", "corolla"]
	var group_b: Array[String] = ["super_exotic", "suv_family", "van_cargo"]
	for field in ["masa_kg", "batalla_m", "agarre_lateral", "frenada_max"]:
		_check.call(_distinct(field, group_a),
			"%s distingue aston_gt/ls400/corolla" % field)
		_check.call(_distinct(field, group_b),
			"%s distingue super_exotic/suv_family/van_cargo" % field)


func _distinct(field: String, ids: Array) -> bool:
	var values := {}
	for id in ids:
		values[str(VehicleCatalog.model(String(id)).get(field, ""))] = true
	return values.size() == ids.size()


## [136] Consola de arranque: sin --car no pide nada y crea junto al jugador.
func _cli() -> void:
	print("[136] 5B: consola de vehículos en runtime")
	var cli_script = load(CLI_PATH)
	_check.call(cli_script != null, "la CLI de vehículos carga en runtime")
	if cli_script == null:
		return
	var player := _tree.get_first_node_in_group("player") as Node3D
	var cli: Node = cli_script.new()
	cli.name = "Slice13VehicleCli"
	_tree.root.add_child(cli)
	_check.call(String(cli.call("requested_model")) == "",
		"sin --car la CLI no pide ningún modelo")
	var expected := {"aston_gt": "aston_gt", "aston": "aston_gt",
		"lexus": "ls400"}
	for alias in expected:
		var body := cli.call("spawn_model_near_player", alias) as VehicleBody3D
		_check.call(body != null,
			"spawn_model_near_player('%s') devuelve un VehicleBody3D" % alias)
		if body == null:
			continue
		var distance := body.global_position.distance_to(
			player.global_position) if player != null else 0.0
		_check.call(String(body.get("vehicle_class")) == expected[alias]
			and (player == null or distance <= 9.0),
			"'%s' crea %s junto al jugador (%.1f m)"
			% [alias, expected[alias], distance])
		body.free()
		_check.call(not is_instance_valid(body),
			"el coche de '%s' se libera sin quedarse vivo" % alias)
	cli.free()
	_check.call(not is_instance_valid(cli)
		and _tree.root.find_child("Slice13VehicleCli", true, false) == null,
		"la CLI temporal se retira sin dejar nodos")


## [137] Economía: cubos de barrio, acabado y alerta por tier.
func _economy() -> void:
	print("[137] 5B: economía de distrito")
	for hood in PICKS:
		var picks_ok := true
		for pick in PICKS[hood]:
			if DistrictEconomy.pick_model(StringName(hood), float(pick[0])) \
					!= String(pick[1]):
				picks_ok = false
		_check.call(picks_ok, "%s respeta sus pesos acumulados" % hood)
	var weights_ok := true
	for hood in DistrictEconomy.NEIGHBORHOODS:
		var total := 0.0
		for entry in DistrictEconomy.models(hood):
			total += float(entry[1])
			if VehicleCatalog.resolve(String(entry[0])) != String(entry[0]):
				weights_ok = false
		if not is_equal_approx(total, 1.0):
			weights_ok = false
	_check.call(weights_ok, "las cuatro mezclas suman 1.0 con ids canónicos")
	_check.call(DistrictEconomy.finish_factor(&"centro") == 1.0
		and DistrictEconomy.finish_factor(&"residencial") == 1.0
		and DistrictEconomy.finish_factor(&"industrial") == 0.62
		and DistrictEconomy.finish_factor(&"puerto") == 0.55,
		"el acabado baja en industrial y puerto")
	var report := DistrictEconomy.report()
	_check.call(report.contains("centro:") and report.contains("puerto:"),
		"report() resume las cuatro mezclas")
	_check.call(DistrictEconomy.alert_multiplier("corolla") == 1.0
		and DistrictEconomy.alert_multiplier("ls400") == 1.4
		and DistrictEconomy.alert_multiplier("aston_gt") == 1.8
		and DistrictEconomy.alert_multiplier("super_exotic") == 1.8,
		"alerta ECONOMY 1.0, EXECUTIVE 1.4 y LUXURY/EXOTIC 1.8")
	_check.call(DistrictEconomy.alert_multiplier("sports") == 1.0
		and DistrictEconomy.alert_multiplier("sedan") == 1.0,
		"los alias heredados no alteran la alerta base")


## [138] WantedManager: el modelo robado modula la amenaza con la economía.
func _wanted_factor() -> void:
	print("[138] 5B: amenaza por valor del vehículo robado")
	if _wanted == null:
		_check.call(false, "WantedManager disponible para car_theft")
		return
	var was_dead := false
	if _signals != null:
		was_dead = bool(_signals.get("is_player_dead"))
		_signals.set("is_player_dead", false)
	var cases: Array = [["", 10.0], ["ls400", 14.0],
		["aston_gt", 18.0], ["sports", 10.0]]
	for entry in cases:
		_wanted.call("clear_wanted")
		_wanted.call("add_crime", "car_theft", entry[0])
		var threat := float(_wanted.get("threat"))
		_check.call(is_equal_approx(threat, float(entry[1])),
			"car_theft '%s' suma %.1f (%.1f)"
			% [entry[0], entry[1], threat])
	_wanted.call("set_stars", 0)
	if _signals != null:
		_signals.set("is_player_dead", was_dead)


## [139] Silueta y pintura: BodyShell/Chassis listos para VehicleSilhouette.
func _silhouette() -> void:
	print("[139] 5B: silueta del coche y gancho de pintura")
	var builder = load(FACTORY_PATH)
	_check.call(builder != null, "traffic_factory carga en runtime")
	if builder == null:
		return
	var orphans_before := int(Performance.get_monitor(
		Performance.OBJECT_ORPHAN_NODE_COUNT))
	var car = builder.create("corolla")
	_check.call(car is VehicleBody3D, "la fábrica crea un corolla de catálogo")
	if car == null:
		return
	var parent: Node = _district if _district != null else _tree.root
	parent.add_child(car)
	var shell := car.get_node_or_null("BodyShell") as MeshInstance3D
	var chassis := car.get_node_or_null("Chassis") as MeshInstance3D
	_check.call(shell != null and shell.mesh != null,
		"el coche monta BodyShell con malla fundida")
	_check.call(chassis != null and chassis.mesh != null,
		"el Chassis sigue separado para el repintado y la silueta")
	var paint: Material = null
	if chassis != null and chassis.mesh != null:
		paint = chassis.get_active_material(0)
		if paint == null and chassis.mesh is PrimitiveMesh:
			paint = (chassis.mesh as PrimitiveMesh).material
	var paint_name := paint.get_class() if paint != null else "material nulo"
	# El hook de VehicleSilhouette aún puede no estar: se informa sin fallar.
	_check.call(paint != null,
		"el Chassis conserva pintura %s (VehicleSilhouette %s)"
		% [paint_name, "conectada" if paint is ShaderMaterial else "pendiente"])
	car.free()
	var orphans_after := int(Performance.get_monitor(
		Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check.call(not is_instance_valid(car) and orphans_after <= orphans_before,
		"el coche de prueba se libera sin huérfanos (%d -> %d)"
		% [orphans_before, orphans_after])
