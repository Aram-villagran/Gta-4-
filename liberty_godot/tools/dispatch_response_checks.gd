extends Node
## Verificación determinista de los Códigos de Despacho sobre el distrito
## cargado: el HUD muestra el nivel real de la policía, no queda ninguna estrella
## a la vista del jugador y cambiar de coche sin ser visto baja la amenaza una
## sola vez por avistamiento.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const SWAP_PATH := "res://scripts/police/vehicle_swap_evasion.gd"
const SCRIPTS_DIR := "res://scripts"
## Pruebas embebidas en scripts/: su texto solo sale en el log.
const TESTS_DIR := "res://scripts/tests"
## Sitio alejado de la ciudad: sin testigos ni policía que lo cambien todo.
const EMPTY_SITE := Vector3(1500.0, 1.0, 1500.0)
const FRAME := 0.016

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _traffic := TrafficFreeze.new()
var _wanted: Node = null
var _indicator: Control = null
var _swap: Node = null
var _cars: Array[Node3D] = []


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	_traffic.freeze(_tree)
	_wanted = _tree.root.get_node("WantedManager")
	_indicator = _district.get_node("HUD").get_node_or_null("ThreatIndicator") as Control
	for node in _district.find_children("*", "Node", true, false):
		if node.get_script() != null and node.get_script().resource_path == SWAP_PATH:
			_swap = node
	_check.call(_indicator != null and _swap != null,
		"despacho: el distrito monta el indicador y la evasión por cambio de coche")
	# Una llamada heredada de otra suite dejaría el indicador visible.
	var witness := _district.find_child("WitnessSystem", true, false)
	if witness != null:
		witness.call("cancel")
	_check_hud_levels()
	_check_hud_cache()
	_check_console()
	_check_no_stars()
	_check_swap()
	_wanted.call("clear_wanted")
	_traffic.thaw()


## Texto que enseña el indicador tras un cuadro.
func _status() -> String:
	_indicator.call("_process", FRAME)
	return _indicator.get("_status")


func _see() -> void:
	_wanted.call("saw", Vector3.ZERO, _wanted.call("current_signature"))


## Último avistamiento hace `seconds`.
func _unseen(seconds: float) -> void:
	_wanted.set("_last_seen_time", float(_wanted.get("_time")) - seconds)


func _check_hud_levels() -> void:
	var labels := {}
	var good := true
	for level in range(1, 7):
		_wanted.call("set_stars", level)
		_see()
		var text := _status()
		good = good and text.begins_with("CÓDIGO %d · " % level) \
			and text.ends_with("(CONFIRMADO)") and _indicator.visible
		labels[text] = true
	_check.call(good and labels.size() == 6, "despacho: el HUD muestra los seis códigos (%s)" % [labels.keys()])
	_unseen(5.0)
	_check.call(_status().ends_with("(BÚSQUEDA)"), "despacho: al perderte de vista pasa a BÚSQUEDA")
	# Mismos umbrales e histéresis que la policía: 27,5 sube y 24,5 baja.
	_wanted.call("clear_wanted")
	var seen: Array[int] = []
	for threat: float in [14.9, 15.0, 27.4, 27.5, 24.6, 24.4]:
		_wanted.call("set_threat", threat)
		var shown := 0 if _status() == "SIN REPORTE" else int(_status().get_slice(" ", 1))
		seen.append(shown if shown == int(_wanted.get("stars")) else -1)
	_check.call(seen == [0, 1, 1, 2, 2, 1], "despacho: el código sigue los umbrales de la policía %s" % [seen])
	_wanted.call("clear_wanted")
	_check.call(_status() == "SIN REPORTE" and not _indicator.visible, "despacho: en calma el indicador se oculta")


## Mientras nada cambie, el indicador reutiliza el texto ya hecho.
func _check_hud_cache() -> void:
	_wanted.call("set_stars", 3)
	_see()
	_status()
	_indicator.set("_status", "centinela")
	var kept := _status() == "centinela" and _status() == "centinela"
	_wanted.call("set_stars", 4)
	_check.call(kept and _status().begins_with("CÓDIGO 4"),
		"despacho: el texto solo se rehace cuando cambia el código")


func _check_console() -> void:
	var console := _district.get_node("CheatConsole")
	var spanish := String(console.call("execute", "codigo 4"))
	var by_code := int(_wanted.get("stars"))
	console.call("execute", "stars 2")
	_check.call(by_code == 4 and spanish.contains("Código de despacho: 4") and int(_wanted.get("stars")) == 2,
		"despacho: la consola acepta «codigo» y conserva «stars»")
	var visible_text := spanish + String(console.call("execute", "stars")) + String(console.call("execute", "help"))
	# Dos veces: la primera respuesta depende de cómo estuvieran y la segunda los repone.
	visible_text += String(console.call("execute", "k9")) + String(console.call("execute", "k9"))
	visible_text += String(_tree.root.get_node("RecordsManager").call("summary"))
	_check.call(not _has_star(visible_text), "despacho: consola y récords hablan de códigos, no de estrellas")


func _has_star(text: String) -> bool:
	return text.contains("★") or text.to_lower().contains("estrella")


## Ni los nodos vivos con texto ni las cadenas del juego mencionan estrellas. El
## nombre antiguo de la orden de consola se conserva, pero no se muestra.
func _check_no_stars() -> void:
	var on_screen: Array[String] = []
	for node in _district.find_children("*", "", true, false):
		for property: StringName in [&"text", &"placeholder_text"]:
			var value: Variant = node.get(property)
			if value is String and _has_star(value):
				on_screen.append(String(node.name))
	_check.call(on_screen.is_empty(), "despacho: ningún texto en pantalla lleva estrellas %s" % [on_screen])
	var found: Array[String] = []
	_scan(SCRIPTS_DIR, found)
	_check.call(found.is_empty(), "despacho: ninguna cadena de scripts/ lleva estrellas %s" % [found])


func _scan(dir: String, found: Array[String]) -> void:
	for child in DirAccess.get_directories_at(dir):
		if dir.path_join(child) != TESTS_DIR:
			_scan(dir.path_join(child), found)
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".gd"):
			continue
		for line in FileAccess.get_file_as_string(dir.path_join(file)).split("\n"):
			var code := line.get_slice("#", 0)
			if _has_star(code) and not code.contains("\"stars\", \"estrellas\":") \
					and not code.contains("&\"estrella\""):  # el sitio &"estrella" es un lugar del mapa
				found.append("%s: %s" % [file, code.strip_edges()])


## Sube a un coche en marcha (sin animación) y deja `unseen` segundos sin vista.
func _drive(car: Node3D, unseen: float) -> float:
	(car as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -3.0)
	_district.call("_enter_vehicle", car)
	_unseen(unseen)
	_tick_swap()
	return float(_wanted.get("threat"))


func _leave() -> void:
	(_district.get("_vehicle") as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -3.0)
	_district.call("_exit_vehicle")


func _check_swap() -> void:
	var player := _tree.get_first_node_in_group("player") as Node3D
	var home := player.global_transform
	_check.call(_district.get("_vehicle") == null, "despacho: la prueba del coche empieza a pie")
	_spawn_cars()
	_wanted.call("clear_wanted")
	_tick_swap()
	_wanted.call("set_stars", 4)
	var full := float(_wanted.get("threat"))
	_check.call(is_equal_approx(_drive(_cars[0], 5.0), full), "despacho: sin que te hayan visto no hay nada que despistar")
	_see()
	_tick_swap()
	_unseen(5.0)
	_tick_swap()
	_leave()
	var same := _drive(_cars[0], 5.0)
	_check.call(is_equal_approx(same, full), "despacho: salir y volver al mismo coche no baja la amenaza")
	_leave()
	_check.call(is_equal_approx(_drive(_cars[1], 1.0), full), "despacho: si acaban de verte, el coche nuevo no despista")
	var relieved := _drive_on(5.0)
	_check.call(is_equal_approx(relieved, full - 18.0) and _status().begins_with("CÓDIGO 3"),
		"despacho: sin que te vean, el coche nuevo baja la amenaza y el código (%.1f → %.1f)" % [full, relieved])
	_leave()
	_check_no_farming(relieved)
	_leave()
	for car in _cars:
		car.free()
	_cars.clear()
	player.global_transform = home


## Un avistamiento da un solo alivio, y los coches ya vistos no dan ninguno.
func _check_no_farming(relieved: float) -> void:
	var back := _drive(_cars[0], 5.0)
	_leave()
	var third := _drive(_cars[2], 5.0)
	_check.call(is_equal_approx(back, relieved) and is_equal_approx(third, relieved),
		"despacho: alternar coches no da más alivio sin otro avistamiento")
	_see()
	_tick_swap()
	_leave()
	_check.call(is_equal_approx(_drive(_cars[1], 5.0), relieved), "despacho: tampoco vale volver a uno ya conocido")


func _spawn_cars() -> void:
	for i in 3:
		var car: Node3D = load(FACTORY_PATH).create("sedan")
		car.get_node("TheftReaction").free()  # sin dueño que baje a pelear (azar)
		_tree.root.add_child(car)
		car.global_position = EMPTY_SITE + Vector3(6.0 * i, 0.0, 0.0)
		_cars.append(car)


## Una revisión del módulo por su vía normal.
func _tick_swap() -> void:
	_swap.call("_process", 1.0)


## Sigue al volante sin que le vean.
func _drive_on(unseen: float) -> float:
	_unseen(unseen)
	_tick_swap()
	return float(_wanted.get("threat"))
