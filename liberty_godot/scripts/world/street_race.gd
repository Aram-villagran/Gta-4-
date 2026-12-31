extends Node3D
## Carrera callejera nocturna en Chihuahua: 2 vueltas por las calles x = 100 y 200,
## z = 5350 y 5650, con salida a media cuadra mirando a +X. Van sin camellón. Tres deportivos rivales esperan en
## parrilla y avanzan por transform (freeze = true), nunca por física, para no
## desintegrarse en headless. Grupos "street_race" e "interactables".
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const RaceProps := preload("res://scripts/world/street_race_props.gd")

const START := RaceProps.START
const TRACK: Array[Vector3] = [
	START, Vector3(200.0, 0.0, 5650.0), Vector3(200.0, 0.0, 5350.0),
	Vector3(100.0, 0.0, 5350.0), Vector3(100.0, 0.0, 5650.0),
]
const LAPS_TO_WIN := 2
const RIVAL_SPEED := 18.0
const RIVAL_SPEED_STEP := 0.7
const GRID_LATERAL: Array[float] = [-2.4, 0.0, 2.4]
const GRID_SPACING := 4.5
const PLAYER_RADIUS := 12.0
const ENTRY_RADIUS := 25.0
## Radio de paso de cada esquina: la vuelta exige cruzar las cuatro en orden.
const CHECKPOINT_RADIUS := 20.0
const BET_DEFAULT := 100
## Altura del origen del coche para que las ruedas toquen el asfalto (y = 0).
const RIDE_HEIGHT := 0.95

var _anchor := Vector3.ZERO
var _night_override = null
var _active := false
var _finished := false
var _bet := 0
var _payout := 0
var _result := ""
var _player_laps := 0
var _next_checkpoint := 0
var _player_ref = null
var _racers: Array = []
var _rival_distance: Array[float] = []
var _rival_laps: Array[int] = []
var _segments: Array[float] = []
var _loop_length := 0.0
func _enter_tree() -> void:
	add_to_group("street_race")
	add_to_group("interactables")
	global_position = _anchor
func _ready() -> void:
	_loop_length = 0.0
	for i in TRACK.size():
		var length := TRACK[i].distance_to(TRACK[(i + 1) % TRACK.size()])
		_segments.append(length)
		_loop_length += length
	RaceProps.build_circuit(self)
	$NeonPosts.visible = false
	RaceProps.build_finish_line(self)
	_build_racers()
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	_anchor = anchor
	position = anchor

## Los rivales son hijos del módulo: se sueltan al salir y no dejan referencias.
func _exit_tree() -> void:
	for racer in _racers:
		if is_instance_valid(racer) and racer.get_parent() == self:
			racer.queue_free()
	_racers.clear()
	_rival_distance.clear()
	_rival_laps.clear()
	_player_ref = null
	_active = false
func _physics_process(delta: float) -> void:
	if not _active or _finished:
		return
	_update_rivals(delta)
	_update_player_tracking()


# --- API de juego y de prueba -------------------------------------------
func is_active() -> bool: return _active
func racers() -> Array: return _racers.duplicate()
func racer_count() -> int: return _racers.size()
func player_laps() -> int: return _player_laps
func payout() -> int: return _payout
func track_points() -> Array: return [TRACK[0], TRACK[1], TRACK[2], TRACK[3], TRACK[4]]
func start_position() -> Vector3: return _anchor + START
func lap_of(racer) -> int:
	if racer != null and racer == _player_ref:
		return _player_laps
	var index := _racers.find(racer)
	return _rival_laps[index] if index >= 0 else 0

## Fuerza el resultado de DayNight.is_night(), `null` devuelve el control real.
func set_night_override(value) -> void:
	_night_override = value
func start_race(player, bet: int = 100) -> String:
	if not _is_night():
		return "Solo se corre de noche"
	var vehicle = _player_vehicle(player)
	if not is_instance_valid(vehicle):
		return "Necesitas un coche"
	var amount := maxi(bet, 0)
	if GlobalMoney.money < amount:
		return "Sin dinero"
	if vehicle.global_position.distance_to(start_position()) > ENTRY_RADIUS:
		return "Acércate a la salida"
	if not GlobalMoney.spend(amount):
		return "Sin dinero"
	_bet = amount
	_payout = 0
	_result = ""
	_finished = false
	_active = true
	$NeonPosts.visible = true
	_player_laps = 0
	_next_checkpoint = 0
	_player_ref = vehicle
	for i in _racers.size():
		_rival_laps[i] = 0
		_rival_distance[i] = -GRID_SPACING * float(i)
		_place_racer(i)
	return "Carrera iniciada: 2 vueltas, apuesta $%d" % _bet

## Checkpoints por vuelta: las cuatro esquinas posteriores a la salida.
func checkpoint_count() -> int: return TRACK.size() - 1
func next_checkpoint() -> int: return _next_checkpoint

## La meta solo paga con los checkpoints cruzados en orden y el coche allí.
func track_player_lap(player) -> bool:
	if not _active or _finished \
			or _next_checkpoint < checkpoint_count():
		return false
	var vehicle = _player_vehicle(player)
	if not is_instance_valid(vehicle):
		return false
	if vehicle.global_position.distance_to(start_position()) > PLAYER_RADIUS:
		return false
	_player_laps += 1
	_next_checkpoint = 0
	if _player_laps >= LAPS_TO_WIN:
		finish_race(true)
	return true
func finish_race(player_won: bool) -> String:
	if _finished:
		return _result
	_finished = true
	_active = false
	$NeonPosts.visible = false
	if player_won:
		_payout = _bet * 2
		GlobalMoney.add(_payout)
		_result = "Has ganado $%d" % _payout
	else:
		_payout = 0
		_result = "Has perdido la apuesta"
	return _result

## Prompt del hub de interacción: se llama get_prompt como el resto de módulos.
func get_prompt(player = null) -> String:
	var actor = _player_vehicle(player)
	if actor == null: actor = player
	if not is_instance_valid(actor) \
			or actor.global_position.distance_to(start_position()) > ENTRY_RADIUS:
		return ""
	if _active:
		return "Carrera en curso — vuelta %d/%d" % [_player_laps + 1, LAPS_TO_WIN]
	return "E — Carrera callejera ($%d)" % BET_DEFAULT
func interact(player = null) -> String:
	return "Carrera en curso" if _active else start_race(player, BET_DEFAULT)

## La carrera se corre dentro del coche: E interactúa en vez de bajarse.
func requires_vehicle() -> bool: return true


# --- Estado y movimiento -------------------------------------------------
func _is_night() -> bool:
	if _night_override != null:
		return bool(_night_override)
	var day_night := get_node_or_null("/root/DayNight")
	return day_night != null and bool(day_night.is_night())
func _player_vehicle(player = null):
	if is_instance_valid(player) and player.is_in_group("player_vehicle"):
		return player
	if not is_inside_tree(): return null
	return get_tree().get_first_node_in_group("player_vehicle")
func _update_player_tracking() -> void:
	if not is_instance_valid(_player_ref):
		_player_ref = _player_vehicle()
	if _player_ref == null:
		return
	var position3: Vector3 = _player_ref.global_position
	if _next_checkpoint < checkpoint_count():
		if position3.distance_to(TRACK[_next_checkpoint + 1]) <= CHECKPOINT_RADIUS:
			_next_checkpoint += 1
		return
	if position3.distance_to(start_position()) <= PLAYER_RADIUS:
		track_player_lap(_player_ref)
func _update_rivals(delta: float) -> void:
	if _loop_length <= 0.0:
		return
	for i in _racers.size():
		if not is_instance_valid(_racers[i]) or _rival_laps[i] >= LAPS_TO_WIN:
			continue
		_rival_distance[i] += \
			(RIVAL_SPEED + RIVAL_SPEED_STEP * float(i - 1)) * delta
		_rival_laps[i] = clampi(int(floor(_rival_distance[i] / _loop_length)),
			0, LAPS_TO_WIN)
		_place_racer(i)
		if _rival_laps[i] >= LAPS_TO_WIN:
			finish_race(false)
			return


# --- Circuito ------------------------------------------------------------
func _path_point(distance: float) -> Vector3:
	var d := fposmod(distance, maxf(_loop_length, 0.001))
	for i in TRACK.size():
		var length: float = _segments[i] if i < _segments.size() else 0.0
		if d <= length:
			var b: Vector3 = TRACK[(i + 1) % TRACK.size()]
			return TRACK[i].lerp(b, d / maxf(length, 0.001))
		d -= length
	return TRACK[0]
func _place_racer(index: int) -> void:
	if index < 0 or index >= _racers.size() \
			or not is_instance_valid(_racers[index]):
		return
	var direction := (_path_point(_rival_distance[index] + 0.5) \
		- _path_point(_rival_distance[index] - 0.5)).normalized()
	if direction.length_squared() < 0.5:
		direction = Vector3.RIGHT
	var right := direction.cross(Vector3.UP).normalized()
	var local := _path_point(_rival_distance[index]) + right * GRID_LATERAL[index]
	local.y = RIDE_HEIGHT
	# El frente del vehículo es -Z: este yaw lo alinea con la pista.
	var yaw := atan2(-direction.x, -direction.z)
	_racers[index].global_transform = Transform3D(Basis(Vector3.UP, yaw),
		to_global(local))
func _build_racers() -> void:
	var livery: Array[Color] = [RaceProps.NEON_PINK, RaceProps.NEON_BLUE, Color(0.72, 0.25, 1.0)]
	for i in 3:
		var racer: VehicleBody3D = TrafficFactory.create("sports")
		racer.name = "Racer%d" % (i + 1)
		# Congelados siempre: se mueven por transform, no por física, así que
		# no necesitan gravedad ni fuerzas y no pueden desintegrarse.
		racer.freeze = true
		racer.set_meta(VehicleAccess.SCENERY, true)
		add_child(racer)
		# Después de add_child: Godot reactiva el proceso al entrar en el árbol y su
		# _ready lo apunta al tráfico, que lo descongelaba y sacaba de la parrilla.
		racer.set_physics_process(false)
		racer.remove_from_group("traffic")
		RaceProps.paint_racer(racer, livery[i])
		_racers.append(racer)
		_rival_distance.append(-GRID_SPACING * float(i))
		_rival_laps.append(0)
		_place_racer(i)
