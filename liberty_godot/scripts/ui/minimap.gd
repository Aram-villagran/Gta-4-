extends Control
## Minimapa vectorial del corredor: gira con el jugador y se aleja al correr.
## Por cuadro solo se mueven nodos ya creados. Los grupos se consultan a 5 Hz.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const Roads := preload("res://scripts/ui/minimap_roads.gd")
const Icon := preload("res://scripts/ui/minimap_icon.gd")
const Atlas := preload("res://scripts/ui/minimap_atlas.gd")
const Frame := preload("res://scripts/ui/minimap_frame.gd")
const MASK := preload("res://scripts/ui/minimap_mask.gdshader")

const LAND := Color(0.16, 0.17, 0.17)
const MARKER_COLOR := Color(0.3, 0.92, 0.42)
const CLUB_COLOR := Color(0.76, 0.36, 1.0)
const POLICE_RED := Color(1.0, 0.36, 0.32)
const POLICE_BLUE := Color(0.42, 0.66, 1.0)
const POLICE_SCALE := Vector2(0.72, 0.72)
## Metros visibles del centro al borde: a pie y a FAST_KMH o más.
const VIEW_WALK := 130.0
const VIEW_FAST := 280.0
const FAST_KMH := 120.0
const TURN_RATE := 14.0
const ZOOM_RATE := 2.0
const REFRESH_INTERVAL := 0.2
## shortcut: con más marcas a la vista no salen las sobrantes, subir si pasa.
const MARKER_SLOTS := 24
const POLICE_SLOTS := 12

var _player: Node3D = null
var _vehicle: Node3D = null
var _elapsed := 0.0
var _time := 0.0
var _refresh := 0.0
var _heading := 0.0
var _view := VIEW_WALK
var _fresh := true
var _center := Vector2.ZERO
var _radius := 80.0
var _map := Transform2D.IDENTITY
var _origin := Vector2.ZERO
var _roads: Roads = null
var _frame: Frame = null
var _north: Icon = null
var _arrow: Icon = null
var _sheet: Texture2D = null
var _mask: ShaderMaterial = null
var _markers: Array[Icon] = []
var _police: Array[Icon] = []


func _ready() -> void:
	_sheet = Atlas.build(self)
	_mask = ShaderMaterial.new()
	_mask.shader = MASK
	_roads = Roads.new()
	_roads.name = "Roads"
	_roads.material = _mask
	add_child(_roads)
	for i in MARKER_SLOTS:
		_markers.append(_add_icon())
	for i in POLICE_SLOTS:
		_police.append(_add_icon())
		_police[i].scale = POLICE_SCALE
	_frame = Frame.new()
	add_child(_frame)
	_north = _add_icon()
	_north.assign(null, Icon.Kind.NORTE, Color.WHITE)
	_arrow = _add_icon()
	_arrow.assign(null, Icon.Kind.JUGADOR, Color.WHITE)
	_north.visible = true
	_arrow.visible = true
	item_rect_changed.connect(_fit)
	_fit()


func _add_icon() -> Icon:
	var icon := Icon.new()
	icon.sheet = _sheet
	icon.visible = false
	add_child(icon)
	return icon


## La máscara trabaja en coordenadas del lienzo: cambia si se mueve el control.
func _fit() -> void:
	_center = size * 0.5
	_radius = minf(size.x, size.y) * 0.5 - 4.0
	_mask.set_shader_parameter(&"center", global_position + _center)
	_mask.set_shader_parameter(&"radius", _radius)
	_frame.position = _center
	_arrow.position = _center
	_frame.radius = _radius
	_frame.queue_redraw()
	queue_redraw()


func _draw() -> void:
	draw_circle(_center, _radius, LAND, true, -1.0, true)


func set_player(player: Node3D) -> void:
	_player = player
	_fresh = true


func set_vehicle(vehicle: Node3D) -> void:
	_vehicle = vehicle


func _process(delta: float) -> void:
	_elapsed += delta
	if not (_fresh or LightFrame.now()):
		return
	delta = _elapsed
	_elapsed = 0.0
	var target := _current_target()
	_roads.visible = target != null
	if target == null:
		return
	_time += delta
	_follow(target, delta)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH_INTERVAL
		_refresh_icons()
	_place_icons()


func _current_target() -> Node3D:
	if _vehicle != null and is_instance_valid(_vehicle):
		return _vehicle
	if _player != null and is_instance_valid(_player):
		return _player
	return null


## Rumbo arriba. En `_fresh` se coloca de golpe para no girar desde el norte.
func _follow(target: Node3D, delta: float) -> void:
	var at := target.global_position
	var forward := -target.global_basis.z
	var kmh := 0.0
	if target == _vehicle and target.has_method(&"speed_kmh"):
		kmh = absf(target.call(&"speed_kmh"))
	var view := lerpf(VIEW_WALK, VIEW_FAST, clampf(kmh / FAST_KMH, 0.0, 1.0))
	var heading := _heading
	if Vector2(forward.x, forward.z).length_squared() > 0.01:
		heading = -PI * 0.5 - atan2(forward.z, forward.x)
	if _fresh:
		_fresh = false
		_heading = heading
		_view = view
	_heading = lerp_angle(_heading, heading, 1.0 - exp(-TURN_RATE * delta))
	_view = lerpf(_view, view, 1.0 - exp(-ZOOM_RATE * delta))
	_origin = Vector2(at.x, at.z)
	_map = Transform2D(_heading, Vector2.ONE * (_radius / _view), 0.0, _center)
	_map.origin = _center - _map.basis_xform(_origin)
	_roads.transform = _map
	_north.position = _center + Vector2.UP.rotated(_heading) * _radius


func _refresh_icons() -> void:
	var used := 0
	for node in get_tree().get_nodes_in_group(&"map_markers"):
		used = _offer(_markers, used, node as Node3D, Icon.kind_for(node),
			node.get_meta(&"map_color", MARKER_COLOR))
	var club := get_tree().get_first_node_in_group(&"club_entrance") as Node3D
	used = _offer(_markers, used, club, Icon.Kind.CLUB, CLUB_COLOR)
	var spray := get_tree().get_first_node_in_group(&"pay_n_spray") as Node3D
	if spray != null and not spray.is_in_group(&"map_markers"):
		used = _offer(_markers, used, spray, Icon.Kind.TALLER, MARKER_COLOR)
	_release_from(_markers, used)
	used = 0
	for node in get_tree().get_nodes_in_group(&"police"):
		used = _offer(_police, used, node as Node3D, Icon.Kind.POLICIA, Color.WHITE)
	_release_from(_police, used)


## Ocupa el siguiente icono libre si el nodo se vería. Devuelve los ocupados.
func _offer(pool: Array[Icon], used: int, node: Node3D, kind: Icon.Kind, color: Color) -> int:
	if node == null or used >= pool.size():
		return used
	var at := node.global_position
	if not Icon.is_sticky(kind) and Vector2(at.x, at.z).distance_to(_origin) > _view * 1.2:
		return used
	pool[used].assign(node, kind, color)
	return used + 1


func _release_from(pool: Array[Icon], first: int) -> void:
	for i in range(first, pool.size()):
		pool[i].release()


func _place_icons() -> void:
	for icon in _markers:
		_place(icon)
	var color := POLICE_RED if fmod(_time, 0.5) < 0.25 else POLICE_BLUE
	for icon in _police:
		_place(icon)
		icon.modulate = color


func _place(icon: Icon) -> void:
	if icon.source == null or not is_instance_valid(icon.source):
		icon.visible = false
		return
	var at := icon.source.global_position
	var offset := _map * Vector2(at.x, at.z) - _center
	var rim := _radius - Icon.DISC - 2.0
	icon.visible = icon.sticky or offset.length_squared() < rim * rim
	icon.position = _center + offset.limit_length(rim)
