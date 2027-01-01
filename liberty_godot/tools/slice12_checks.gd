extends Node
## Rebanada 12 (Fase 5A): fachada de estrellas, decaimiento determinista,
## histéresis, fusión de testigos, ruido del helicóptero, firmas y HUD táctico.

const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const VehiclePaint := preload("res://scripts/visual/vehicle_paint.gd")
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _wanted: Node = null
var _signals: Node = null
var _player: Node = null
var _witness: Node = null
var _custom: Node = null
var _started := false
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_wanted = tree.root.get_node_or_null("WantedManager")
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_player = tree.get_first_node_in_group("player")


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	if _wanted == null or _signals == null or _player == null:
		_check.call(false, "hay WantedManager, GlobalSignals y jugador")
		_done = true
		return
	_signals.is_player_dead = false
	_witness = _district.find_child("WitnessSystem", true, false)
	# El perchero la monta al primer uso.
	_custom = _district.get_node("Slice7World/Wardrobe").call("_customization", _player, true)
	_wanted.set_refuge(false)
	_wanted.set_process(false)
	if _witness != null:
		_witness.call("cancel")
		_witness.set("_cooldown", 0.0)

	_indicator()
	_facade()
	_decay()
	_hysteresis()
	_witness_merge()
	_helicopter()
	_signature()
	_paint()

	_wanted.set_stars(0)
	_wanted.set_process(true)
	_done = true


## [125] El HUD táctico vive y se oculta por completo en calma.
func _indicator() -> void:
	print("[125] 5A: indicador táctico minimalista")
	var hud: Node = _district.get_node_or_null("HUD")
	var indicator: Control = hud.get_node_or_null("ThreatIndicator") if hud != null else null
	_check.call(indicator != null, "el HUD monta el ThreatIndicator")
	if indicator == null:
		return
	_wanted.set_stars(0)
	indicator.call("_process", 0.016)
	_check.call(not indicator.visible, "en calma el indicador se oculta")
	_wanted.add_crime("shots_fired")
	indicator.call("_process", 0.016)
	_check.call(not indicator.visible, "con threat < 15 sigue oculto (%s)" % _wanted.threat)
	_wanted.set_stars(2)
	indicator.call("_process", 0.016)
	_check.call(indicator.visible, "con amenaza el indicador aparece")
	_wanted.set_stars(0)


## [126] set_stars(n) devuelve n y su centro en los siete niveles.
func _facade() -> void:
	print("[126] 5A: ida y vuelta de la fachada de estrellas")
	for level in range(7):
		_wanted.set_stars(level)
		_check.call(_wanted.stars == level and int(_wanted.call("get_stars")) == level,
			"set_stars(%d) devuelve %d" % [level, level])
		_check.call(is_equal_approx(float(_wanted.threat),
			float(ThreatRules.center_for(level))),
			"set_stars(%d) fija el centro" % level)


## [127] El decaimiento cerrado no depende del tamaño del paso.
func _decay() -> void:
	print("[127] 5A: decaimiento cerrado determinista")
	_wanted.set_stars(5)
	_wanted.set("_last_seen_time", -1.0e9)
	var start: float = _wanted.threat
	_wanted._process(10.0)
	var burst: float = _wanted.threat
	_wanted.threat = start
	_wanted.set("_last_seen_time", -1.0e9)
	for i in 10:
		_wanted._process(1.0)
	var stepped: float = _wanted.threat
	_check.call(absf(burst - stepped) <= 0.01,
		"un paso de 10 s y diez de 1 s coinciden (%.3f / %.3f)" % [burst, stepped])
	_check.call(burst < start and burst > 0.0, "el decaimiento baja sin llegar a cero")


## [128] La histéresis de -3 evita el parpadeo en los umbrales.
func _hysteresis() -> void:
	print("[128] 5A: histéresis sin parpadeo")
	_wanted.set_stars(4)
	_wanted.threat = 54.9
	_wanted._sync()
	_check.call(_wanted.stars == 4, "54,9 mantiene 4 estrellas (umbral 55)")
	_wanted.threat = 51.9
	_wanted._sync()
	_check.call(_wanted.stars == 3, "51,9 baja a 3 (margen de -3)")
	_wanted.set_stars(3)
	_wanted.threat = 39.9
	_wanted._sync()
	_check.call(_wanted.stars == 3, "39,9 mantiene 3 estrellas (umbral 40)")
	_wanted.threat = 36.9
	_wanted._sync()
	_check.call(_wanted.stars == 2, "36,9 baja a 2")
	_wanted.set_stars(2)
	_wanted.threat = 27.4
	_wanted._sync()
	_check.call(_wanted.stars == 2, "27,4 mantiene 2 estrellas (umbral 27,5)")


## [129] Un señuelo menor no oculta el homicidio en la llamada al 911.
func _witness_merge() -> void:
	print("[129] 5A: fusión de delitos del testigo")
	if _witness == null:
		_check.call(false, "el distrito monta el sistema de testigos")
		return
	var ped := Node3D.new()
	ped.name = "Slice12Witness"
	ped.add_to_group("pedestrians")
	_district.add_child(ped)
	# Cerca: a más de 300 m sin estrellas el centro de búsqueda vuelve al jugador.
	var here: Vector3 = _tree.get_first_node_in_group("player").global_position
	var spot := here + Vector3(0.0, 0.0, 200.0)
	ped.global_position = spot
	_wanted.set_stars(0)
	_witness.call("cancel")
	_witness.set("_cooldown", 0.0)
	var caller = _witness.call("report_crime", spot, ped, "vehicle_destroyed")
	_check.call(caller == ped, "el delito menor abre la llamada")
	_witness.call("report_crime", spot + Vector3(10, 0, 0), ped, "civilian_killed")
	var loads: Array = _witness.get("_loads")
	_check.call(loads == [15.0, 25.0], "la llamada fusiona 15 + 25 (%s)" % [loads])
	_witness.call("_process", 3.1)
	var merged: float = float(ThreatRules.group([15.0, 25.0]))
	_check.call(is_equal_approx(float(_wanted.threat), merged),
		"la carga fusionada aplica %.1f (%s)" % [merged, _wanted.threat])
	_check.call(_wanted.call("search_center") == spot,
		"el reporte conserva las coordenadas estáticas")
	_witness.call("cancel")
	ped.free()
	_wanted.set_stars(0)


## [130] Los disparos del helicóptero (shots_fired) no suman amenaza.
func _helicopter() -> void:
	print("[130] 5A: el helicóptero no suma amenaza")
	_wanted.set_stars(3)
	var before: float = _wanted.threat
	_signals.emit_shot(Vector3(100.0, 25.0, 0.0), 1)
	_check.call(is_equal_approx(float(_wanted.threat), before),
		"shots_fired no toca threat (%.2f)" % _wanted.threat)
	_check.call(bool(_signals.shots_fired_recently),
		"shots_fired sí enciende la alerta de disparos")


## [131] Cambiar de ropa fuera de vista limpia la firma; a la vista la actualiza.
func _signature() -> void:
	print("[131] 5A: firma por atuendo")
	if _custom == null:
		_check.call(false, "el jugador monta PlayerCustomization")
		return
	_wanted.set_stars(0)
	var pos: Vector3 = _player.global_position
	var preset: int = int((_custom.call("current") as Dictionary).get("preset", 0))
	_wanted.call("clear_wanted")
	var old_sig := String(_wanted.call("current_signature"))
	_wanted.call("saw", pos, old_sig)
	_wanted.call("saw", pos, old_sig)
	_check.call(bool(_wanted.call("recognized")), "la firma vista se reconoce")
	_wanted._process(2.0)
	_custom.call("next_style", "ropa")
	var new_sig := String(_wanted.call("current_signature"))
	_check.call(new_sig != old_sig, "cambiar de ropa cambia la firma")
	_check.call(not bool(_wanted.call("recognized")),
		"fuera de vista, el cambio limpia recognized()")
	_wanted.call("clear_wanted")
	_wanted.call("saw", pos, old_sig)
	_wanted.call("saw", pos, old_sig)
	_custom.call("next_style", "ropa")
	_wanted.call("saw", pos, String(_wanted.call("current_signature")))
	_check.call(bool(_wanted.call("recognized")),
		"a la vista (<= 1,5 s) la firma buscada se actualiza")
	_custom.call("apply", preset)
	_wanted.call("clear_wanted")


## [132] El repintado guarda paint_id y la firma vehicular lo lee.
func _paint() -> void:
	print("[132] 5A: la pintura entra en la firma vehicular")
	var factory = load(FACTORY_PATH)
	var car = factory.create("sedan") if factory != null else null
	if car == null:
		_check.call(false, "la fábrica crea un sedán para pintar")
		return
	_district.add_child(car)
	var color := Color("#33AA66")
	VehiclePaint.repaint(car, color)
	var paint := String(car.get_meta("paint_id", ""))
	_check.call(paint == color.to_html(false), "repintar guarda paint_id (%s)" % paint)
	_check.call(String(_wanted.call("_car_paint", car)) == paint,
		"la firma vehicular lee paint_id")
	_check.call(paint == "33aa66", "el color elegido produce un paint_id estable")
	car.free()
