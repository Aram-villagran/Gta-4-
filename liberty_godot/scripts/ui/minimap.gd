extends Control
## Radar compacto: dibuja jugador (flecha blanca), patrullas cercanas
## (rojo/azul), Club The Triangle (morado) y Pay 'n' Spray (verde) con el
## norte arriba. Fuera de rango las marcas se pegan al borde del anillo.

const VIEW_RADIUS := 90.0
const BG_COLOR := Color(0.02, 0.03, 0.05, 0.74)
const RING_COLOR := Color(0.72, 0.8, 0.92, 0.55)
const PLAYER_COLOR := Color(0.95, 0.97, 1.0)
const POLICE_RED := Color(0.98, 0.24, 0.2)
const POLICE_BLUE := Color(0.3, 0.55, 1.0)
const CLUB_COLOR := Color(0.76, 0.36, 1.0)
const GARAGE_COLOR := Color(0.3, 0.92, 0.42)
## Las consultas de grupo y los redibujos van a esta cadencia, no por frame.
const REFRESH_INTERVAL := 1.0 / 15.0

var _player: Node3D = null
var _vehicle: Node3D = null
var _time := 0.0
var _club: Node3D = null
var _garage: Node3D = null
var _markers: Array[Node3D] = []
var _police: Array[Node3D] = []
var _refresh := 0.0


func set_player(player: Node3D) -> void:
	_player = player


func set_vehicle(vehicle: Node3D) -> void:
	_vehicle = vehicle


func _process(delta: float) -> void:
	_time += delta
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh += REFRESH_INTERVAL
	_update_cache()
	queue_redraw()


## Refresco a 15 Hz: aquí viven las consultas de grupo que antes hacía _draw().
func _update_cache() -> void:
	_markers.clear()
	for node in get_tree().get_nodes_in_group("map_markers"):
		if node is Node3D and is_instance_valid(node):
			_markers.append(node as Node3D)
	_police.clear()
	for node in get_tree().get_nodes_in_group("police"):
		if node is Node3D and is_instance_valid(node):
			_police.append(node as Node3D)
	if _club == null or not is_instance_valid(_club):
		_club = get_tree().get_first_node_in_group("club_entrance") as Node3D
	if _garage == null or not is_instance_valid(_garage):
		_garage = get_tree().get_first_node_in_group("pay_n_spray") as Node3D


func _current_target() -> Node3D:
	if _vehicle != null and is_instance_valid(_vehicle):
		return _vehicle
	if _player != null and is_instance_valid(_player):
		return _player
	return null


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	draw_circle(center, radius, BG_COLOR)
	draw_arc(center, radius, 0.0, TAU, 48, RING_COLOR, 2.0, true)

	var target := _current_target()
	if target == null:
		return
	var origin: Vector3 = target.global_position

	_draw_club_and_garage(center, radius, origin)
	_draw_markers(center, radius, origin)
	_draw_police(center, radius, origin)
	_draw_player(center, target)


## Marcas genéricas: cualquier nodo del grupo "map_markers" con su color en la
## meta "map_color" sale en el radar (los locales entrables se registran así).
func _draw_markers(center: Vector2, radius: float, origin: Vector3) -> void:
	for node in _markers:
		if is_instance_valid(node):
			var color: Color = node.get_meta("map_color", GARAGE_COLOR)
			draw_circle(_blip(center, radius, origin, node.global_position), 3.5, color)


func _draw_club_and_garage(center: Vector2, radius: float, origin: Vector3) -> void:
	if _club != null and is_instance_valid(_club):
		draw_circle(_blip(center, radius, origin, _club.global_position), 4.0, CLUB_COLOR)
	if _garage != null and is_instance_valid(_garage):
		draw_circle(_blip(center, radius, origin, _garage.global_position), 4.0, GARAGE_COLOR)


func _draw_police(center: Vector2, radius: float, origin: Vector3) -> void:
	var color := POLICE_RED if fmod(_time, 0.5) < 0.25 else POLICE_BLUE
	for node in _police:
		if is_instance_valid(node):
			draw_circle(_blip(center, radius, origin, node.global_position), 3.0, color)


func _draw_player(center: Vector2, target: Node3D) -> void:
	var forward: Vector3 = -target.global_transform.basis.z
	var direction := Vector2(forward.x, forward.z)
	if direction.length() < 0.01:
		direction = Vector2(0.0, 1.0)
	direction = direction.normalized()
	var side := Vector2(-direction.y, direction.x)
	var tip := center + direction * 7.0
	var left := center - direction * 4.0 + side * 4.0
	var right := center - direction * 4.0 - side * 4.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), PLAYER_COLOR)


## Convierte una posición del mundo en un punto del radar, pegado al borde
## si queda fuera del radio visible.
func _blip(center: Vector2, radius: float, origin: Vector3, world: Vector3) -> Vector2:
	var scale := radius / VIEW_RADIUS
	var offset := Vector2(world.x - origin.x, world.z - origin.z) * scale
	if offset.length() > radius - 4.0:
		offset = offset.normalized() * (radius - 4.0)
	return center + offset
