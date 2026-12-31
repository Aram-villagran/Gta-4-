extends Node
## Presión Táctica: `threat` (0-100) con decaimiento cerrado, avistamientos con
## firma y fachada de estrellas compatible con el resto del juego.
## Autoload: Project Settings → Autoload → WantedManager

const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const Dispatch := preload("res://scripts/police/dispatch_response_solver.gd")
const DistrictEconomy := preload("res://scripts/world/district_economy.gd")
const WantedSystem := preload("res://scripts/ai/wanted_system.gd")
const MAX_STARS := 6
## Avistamientos separados por menos de esto consolidan la firma vista.
const LEARN_WINDOW := 1.5
## Un delito presenciado mantiene la identificación durante este tiempo.
const CRIME_MEMORY := 2.0
## Reincidencia de disparo a policía.
const POLICE_REHIT := 5.0
## En LOCKDOWN, rondar a menos de esto de un policía durante 1,5 s delata.
const LOCKDOWN_RADIUS := 6.0
const LOCKDOWN_TIME := 1.5
const NEVER := -1.0e9

var stars: int = 0
## Calor continuo H en [0, 5] (wanted_system.gd): alerta táctica entre estrellas.
var heat_model := WantedSystem.new()
var threat: float = 0.0
var _state := ThreatRules.STATE_CALM
var _player_dead := false
var _time := 0.0
var _last_seen_time := NEVER
var _last_crime_seen_time := NEVER
var _noise_time := NEVER
var _search_center := Vector3.ZERO
var _seen_signature := ""
var _incident_time := NEVER
var _incident_pos := Vector3.ZERO
var _civilian_counted_time := NEVER
var _civilian_counted_pos := Vector3.ZERO
var _incident_base := 0.0
var _incident_deltas: Array[float] = []
var _shot_budget := ThreatRules.SHOT_CAP
var _shot_timer := 0.0
var _police_hit_time := NEVER
var _lockdown_contact := 0.0
## Refugio (The Triangle): la búsqueda queda anclada al perímetro del local.
var _refuge := false
var _refuge_point := Vector3.ZERO
## Ritmo de decaimiento dentro del refugio: 0 lo congela, 1.25 es un 25 % más rápido.
var _refuge_rate := 0.0

func _ready() -> void:
	GlobalSignals.civilian_killed.connect(_on_civilian_killed)

func _process(delta: float) -> void:
	_time += delta
	_shot_timer -= delta
	if _shot_timer <= 0.0:
		_shot_budget = ThreatRules.SHOT_CAP
		_shot_timer = ThreatRules.SHOT_WINDOW
	_update_lockdown(delta)
	# Morir borra la búsqueda una sola vez: la reaparición es limpia.
	if GlobalSignals.is_player_dead:
		if not _player_dead:
			_player_dead = true
			clear_wanted()
		return
	_player_dead = false
	heat_model.step(delta, _refuge or _time - _last_seen_time < 0.5)
	if _refuge:
		_last_seen_time = _time
		if _refuge_rate > 0.0 and threat > 0.0:
			threat = ThreatRules.decay(threat, delta * _refuge_rate)
			_sync()
	if threat <= 0.0 or _time - _last_seen_time < ThreatRules.GRACE:
		return
	threat = ThreatRules.decay(threat, delta)
	_sync()


## Cuenta el tiempo pegado a la policía con la ciudad en cierre total.
func _update_lockdown(delta: float) -> void:
	if _state != ThreatRules.STATE_LOCKDOWN:
		_lockdown_contact = 0.0
		return
	_lockdown_contact = _lockdown_contact + delta if _police_near(LOCKDOWN_RADIUS) else 0.0


## Fachada entera: fija threat al centro del nivel y sincroniza estrellas.
func set_stars(level: int) -> void:
	var clamped := clampi(level, 0, MAX_STARS)
	if GlobalSignals.is_player_dead:
		clamped = 0
	if clamped == 0:  # sin estrellas no queda calor ni ruido que investigar
		heat_model.reset()
		_noise_time = NEVER
	set_threat(ThreatRules.center_for(clamped))

## Fija la amenaza y cierra el incidente en curso: lo próximo cuenta aparte.
func set_threat(value: float) -> void:
	threat = value
	_incident_time = NEVER
	_sync()

func get_stars() -> int:
	return stars

func add_crime(crime_type: String, model_id := "") -> void:
	# Herir o disparar a un policía comparte la regla de reincidencia.
	if crime_type == "police_shot" or crime_type == "police_injured":
		add_police_hit()
		return
	var delta := ThreatRules.crime_delta(crime_type)
	# El robo escala por el valor del modelo, sin modelo queda la base 10.0.
	if not model_id.is_empty() \
			and (crime_type == "vehicle_stolen" or crime_type == "car_theft"):
		delta *= DistrictEconomy.alert_multiplier(model_id)
	_apply_delta(delta, _player_pos())


## Disparo según el arma, con un presupuesto de 10 puntos por segundo.
func add_shot(weapon: String) -> void:
	var delta := minf(ThreatRules.shot_delta(weapon), _shot_budget)
	if delta <= 0.0:
		return
	_shot_budget -= delta
	_apply_delta(delta, _player_pos())


## Policía herido: el primer impacto pesa 30 y la reincidencia en 5 s suma 8.
func add_police_hit() -> void:
	var delta: float = ThreatRules.crime_delta("police_rehit") \
		if _time - _police_hit_time <= POLICE_REHIT \
		else ThreatRules.crime_delta("police_injured")
	_police_hit_time = _time
	_apply_delta(delta, _player_pos())

func add_impact(mass: float, speed_change: float) -> void:
	_apply_delta(ThreatRules.impact_delta(mass, speed_change), _player_pos())

func add_mass_destruction(mass: float) -> void:
	_apply_delta(ThreatRules.mass_delta(mass), _player_pos())

## Avistamiento: fija el centro de búsqueda y aprende la firma si es continuo.
func saw(pos: Vector3, signature := "") -> void:
	var recent := _time - _last_seen_time <= LEARN_WINDOW
	_last_seen_time = _time
	_search_center = pos
	if recent and not signature.is_empty():
		_seen_signature = signature


## Ruido oído sin ver al jugador: mueve la búsqueda, pero no lo identifica.
func report_noise(pos: Vector3) -> void:
	_search_center = pos
	_noise_time = _time

## ¿Hay un ruido reciente cuyo origen deban revisar las patrullas?
func investigating() -> bool:
	return _time - _noise_time <= ThreatRules.GRACE

## Un disparo oído cerca: mueve la búsqueda al ruido y suma su amenaza.
func apply_noise(pos: Vector3, delta_threat: float) -> void:
	report_noise(pos)
	_apply_delta(delta_threat, pos)

## Llamada al 911 completada: ancla la búsqueda al delito y sube la amenaza.
func apply_witness_load(pos: Vector3, load: float, min_threat: float) -> void:
	_search_center = pos
	_last_crime_seen_time = _time
	set_threat(maxf(threat + load, min_threat))

func search_center() -> Vector3:
	return _refuge_point if _refuge else _search_center


## Dentro del refugio la policía conoce el sitio, no entra y espera fuera.
func set_refuge(active: bool, point := Vector3.ZERO) -> void:
	_refuge = active
	_refuge_point = point
	_refuge_rate = _refuge_rate if active else 0.0

func set_refuge_rate(rate: float) -> void:
	_refuge_rate = maxf(rate, 0.0)

func in_refuge() -> bool:
	return _refuge


## ¿La policía sabe quién es: firma vista, delito reciente o cierre total?
func recognized() -> bool:
	if _refuge:
		return true
	if _time - _last_crime_seen_time <= CRIME_MEMORY:
		return true
	if not _seen_signature.is_empty() and _seen_signature == current_signature():
		return true
	return _state == ThreatRules.STATE_LOCKDOWN and _lockdown_contact >= LOCKDOWN_TIME

func threat_state() -> String:
	return _state


## Segundos desde el último avistamiento, el HUD lo usa para "OCULTO".
func unseen_for() -> float:
	return _time - _last_seen_time

func clear_wanted() -> void:
	_seen_signature = ""
	_civilian_counted_time = NEVER
	_last_crime_seen_time = NEVER
	_lockdown_contact = 0.0
	set_stars(0)

## Aplica un delta agrupando denuncias del mismo incidente (1 s y 20 m).
func _apply_delta(delta: float, pos: Vector3) -> void:
	if delta <= 0.0 or GlobalSignals.is_player_dead:
		return
	heat_model.add_threat(delta)
	var same_incident := _time - _incident_time < ThreatRules.GROUP_WINDOW \
		and pos.distance_to(_incident_pos) < ThreatRules.GROUP_RADIUS
	if same_incident:
		_incident_deltas.append(delta)
	else:
		_incident_base = threat
		_incident_deltas = [delta]
		_incident_time = _time
		_incident_pos = pos
	threat = ThreatRules.clamp_threat(_incident_base + ThreatRules.group(_incident_deltas))
	_sync()


## Recalcula estrellas y estado, emite solo lo que cambia.
func _sync() -> void:
	threat = ThreatRules.clamp_threat(threat)
	var level := Dispatch.threat_to_dispatch_code(threat, stars)
	var state := ThreatRules.state_for(threat)
	if state != _state:
		_state = state
		GlobalSignals.emit_threat_state_changed(_state)
	if level == stars:
		return
	# Un centro viejo mandaría a las patrullas a otra parte del corredor.
	if stars == 0 and _search_center.distance_to(_player_pos()) > 300.0:
		_search_center = _player_pos()
	stars = level
	GlobalSignals.emit_wanted_level_changed(stars)

func _police_near(radius: float) -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return false
	for group in ["police", "police_officers"]:
		for node in AiScheduler.nodes(group):
			var body := node as Node3D
			if body != null and body.global_position.distance_to(player.global_position) <= radius:
				return true
	return false


## Firma que la policía aprende al ver al jugador en ese instante: el coche que
## conduce (id y pintura) o su atuendo.
func current_signature() -> String:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return ""
	var boarding := player.get_node_or_null("VehicleBoarding")
	if boarding != null and bool(boarding.call("driving")):
		var car := boarding.get("_vehiculo") as Node3D
		if car != null:
			return "veh:%d:%s" % [car.get_instance_id(), _car_paint(car)]
	var custom := player.get_node_or_null("PlayerCustomization")
	if custom != null and custom.has_method("current"):
		# Incluye preset y colores: cambiar de ropa también cambia la firma.
		return "ped:%s" % str(custom.call("current"))
	if custom != null and custom.has_method("current_name"):
		return "ped:%s" % String(custom.call("current_name"))
	return "ped:%d" % player.get_instance_id()

func _car_paint(car: Node3D) -> String:
	var paint := String(car.get_meta("paint_id", ""))
	if not paint.is_empty():
		return paint
	var chassis := car.get_node_or_null("Chassis") as MeshInstance3D
	var mesh := chassis.mesh as PrimitiveMesh if chassis != null else null
	var material := mesh.material as StandardMaterial3D if mesh != null else null
	return material.albedo_color.to_html(false) if material != null else "base"

func _player_pos() -> Vector3:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	return player.global_position if player != null else Vector3.ZERO


## El +25 inmediato de esta muerte ya se aplicó aquí: el testigo no lo repite.
func civilian_killed_already_counted(pos: Vector3) -> bool:
	return _time - _civilian_counted_time <= 2.0 \
		and pos.distance_to(_civilian_counted_pos) <= ThreatRules.GROUP_RADIUS

func _on_civilian_killed(_killer) -> void:
	_civilian_counted_time = _time
	_civilian_counted_pos = _player_pos()
	add_crime("civilian_killed")
