extends Node3D
## Carrera callejera nocturna: 2 vueltas por las calles x = ±50 y z = ±25,
## con salida en (0, 0, 25) mirando a +X. Tres deportivos rivales esperan en
## parrilla y avanzan por transform (freeze = true), nunca por física, para no
## desintegrarse en headless. Grupos "street_race" e "interactables".
const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")

const START := Vector3(0.0, 0.0, 25.0)
const TRACK: Array[Vector3] = [
	Vector3(0.0, 0.0, 25.0), Vector3(50.0, 0.0, 25.0), Vector3(50.0, 0.0, -25.0),
	Vector3(-50.0, 0.0, -25.0), Vector3(-50.0, 0.0, 25.0),
]
## Esquinas de acera: el poste queda fuera de ambas calzadas.
const CORNERS: Array[Vector3] = [
	Vector3(55.0, 0.0, 29.0), Vector3(55.0, 0.0, -29.0),
	Vector3(-55.0, 0.0, -29.0), Vector3(-55.0, 0.0, 29.0),
]
const NEON_PINK := Color(1.0, 0.16, 0.62)
const NEON_BLUE := Color(0.16, 0.52, 1.0)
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
var _active := false; var _finished := false
var _bet := 0; var _payout := 0; var _result := ""
var _player_laps := 0; var _next_checkpoint := 0
var _player_ref = null
var _racers: Array = []
var _rival_distance: Array[float] = []; var _rival_laps: Array[int] = []
var _segments: Array[float] = []; var _loop_length := 0.0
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
	_build_circuit()
	_build_finish_line()
	_build_racers()
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	_anchor = anchor
	position = anchor

## Los rivales son hijos del módulo: se sueltan al salir y no dejan referencias.
func _exit_tree() -> void:
	for racer in _racers:
		if is_instance_valid(racer) and racer.get_parent() == self:
			racer.queue_free()
	_racers.clear(); _rival_distance.clear(); _rival_laps.clear()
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

## Fuerza el resultado de DayNight.is_night(); `null` devuelve el control real.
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
	_bet = amount; _payout = 0; _result = ""
	_finished = false; _active = true
	_player_laps = 0; _next_checkpoint = 0; _player_ref = vehicle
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
	_player_laps += 1; _next_checkpoint = 0
	if _player_laps >= LAPS_TO_WIN:
		finish_race(true)
	return true
func finish_race(player_won: bool) -> String:
	if _finished:
		return _result
	_finished = true
	_active = false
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
func _build_circuit() -> void:
	var posts := Node3D.new(); posts.name = "NeonPosts"; add_child(posts)
	for i in CORNERS.size():
		var color := NEON_PINK if i % 2 == 0 else NEON_BLUE
		_add_box(posts, "Post%d" % (i + 1), Vector3(0.22, 5.0, 0.22),
			CORNERS[i] + Vector3(0.0, 2.68, 0.0), _neon_material(color, 3.4))
		_add_neon_light(posts, CORNERS[i] + Vector3(0.0, 4.98, 0.0),
			color, 3.0, 20.0)
func _build_finish_line() -> void:
	var gate := Node3D.new(); gate.name = "FinishLine"; add_child(gate)
	var pink := _neon_material(NEON_PINK, 3.2)
	var blue := _neon_material(NEON_BLUE, 3.2)
	# Dos franjas luminosas sobre el asfalto (z de 21 a 29).
	_add_box(gate, "LinePink", Vector3(1.6, 0.04, 3.9),
		Vector3(0.0, 0.04, 23.05), pink)
	_add_box(gate, "LineBlue", Vector3(1.6, 0.04, 3.9),
		Vector3(0.0, 0.04, 26.95), blue)
	for side in [-1.0, 1.0]:
		_add_box(gate, "GatePost%d" % int(side), Vector3(0.3, 6.0, 0.3),
			Vector3(0.0, 3.0, 25.0 + side * 4.4), blue)
	_add_box(gate, "GateBeam", Vector3(0.35, 0.35, 9.1),
		Vector3(0.0, 6.0, 25.0), pink)
	_add_neon_light(gate, Vector3(0.0, 5.4, 25.0), NEON_PINK, 3.5, 22.0)
	_add_label("META", Vector3(0.0, 7.5, 25.0), 96, NEON_PINK)
	_add_label("2 VUELTAS", Vector3(0.0, 6.45, 25.0), 64, NEON_BLUE)
func _build_racers() -> void:
	var livery: Array[Color] = [NEON_PINK, NEON_BLUE, Color(0.72, 0.25, 1.0)]
	for i in 3:
		var racer: VehicleBody3D = TrafficFactory.create("sports")
		racer.name = "Racer%d" % (i + 1)
		# Congelados siempre: se mueven por transform, no por física, así que
		# no necesitan gravedad ni fuerzas y no pueden desintegrarse.
		racer.freeze = true
		racer.set_physics_process(false)
		add_child(racer)
		_paint_racer(racer, livery[i])
		_racers.append(racer)
		_rival_distance.append(-GRID_SPACING * float(i)); _rival_laps.append(0)
		_place_racer(i)
func _paint_racer(racer: VehicleBody3D, color: Color) -> void:
	var chassis := racer.get_node_or_null("Chassis") as MeshInstance3D
	if chassis != null and chassis.mesh is BoxMesh:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.emission_enabled = true; material.emission = color
		material.emission_energy_multiplier = 2.4
		chassis.material_override = material
		DayNight.register_emissive(material, 2.4)
	_add_box(racer, "NeonStripe", Vector3(0.6, 0.05, 3.2),
		Vector3(0.0, 0.62, 0.1), _neon_material(color, 3.0))


# --- Piezas visuales -----------------------------------------------------
func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color; material.roughness = 0.4
	material.emission_enabled = true; material.emission = color
	material.emission_energy_multiplier = energy
	DayNight.register_emissive(material, energy)
	return material
func _add_box(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new(); mesh.size = size; mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name; instance.mesh = mesh; instance.position = position3
	parent.add_child(instance)
	return instance
func _add_neon_light(parent: Node3D, position3: Vector3, color: Color,
		energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.position = position3; light.light_color = color
	light.light_energy = energy; light.omni_range = light_range
	parent.add_child(light)
	DayNight.register_light(light, energy)
func _add_label(text: String, position3: Vector3, size: int, color: Color) -> void:
	var label := Label3D.new()
	label.text = text; label.font_size = size; label.pixel_size = 0.018
	label.modulate = color; label.outline_size = 14
	label.outline_modulate = Color(0.02, 0.01, 0.05)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = position3
	add_child(label)
