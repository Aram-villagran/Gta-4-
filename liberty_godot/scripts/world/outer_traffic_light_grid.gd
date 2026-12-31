extends Node3D
## Semáforos de los cruces de RoadGraph: un conjunto fijo que acompaña al
## jugador. Todos se crean al arrancar y el más lejano se muda al cruce libre más
## próximo, así que nada se crea ni se destruye en marcha. Solo llevan luz los
## cruces donde manda una avenida o algo mayor: entre calles hay alto. Cada uno
## se apunta en LaneRoute.lights, que es donde lo buscan los coches.

const OuterLight := preload("res://scripts/world/outer_traffic_light.gd")
const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const CorridorGraph := preload("res://scripts/corridor/corridor_graph.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")

const POOL := 16
## Una mudanza como mucho por revisión: 10 por segundo.
const REFRESH_INTERVAL := 0.1
## Ventaja (m) que debe ofrecer el cruce nuevo para que valga la mudanza.
const HYSTERESIS := 5.0
## Movimiento del jugador (m²) que obliga a revisar de nuevo.
const MOVED_SQ := 1.0
const SIDEWALK := 0.15
## Del borde de la calzada al poste.
const POLE_GAP := 1.0
## Velocidad de la onda verde a lo largo del corredor.
const WAVE_SPEED := 14.0

var _sites := PackedVector3Array()
## Pie del poste y nodo de RoadGraph de cada cruce.
var _corners := PackedVector3Array()
var _nodes := PackedInt32Array()
var _served := PackedByteArray()
var _lights: Array[RigidBody3D] = []
## Índice en _sites del cruce que atiende cada semáforo.
var _site_of := PackedInt32Array()
var _timer := 0.0
var _focus := Vector3.INF


func _ready() -> void:
	_collect_sites()
	for i in mini(POOL, _sites.size()):
		var light := OuterLight.new()
		light.name = "OuterTrafficLight%d" % i
		add_child(light)
		_lights.append(light)
		_site_of.append(i)
		_move(i, i)
	while _relocate_farthest(AiScheduler.focus_pos()):
		pass


func _exit_tree() -> void:
	LaneRoute.lights.clear()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_INTERVAL
	var focus := AiScheduler.focus_pos()
	if focus.distance_squared_to(_focus) < MOVED_SQ:
		return
	if not _relocate_farthest(focus):
		_focus = focus


func _collect_sites() -> void:
	var astar := RoadGraph.graph()
	for id in astar.get_point_count():
		if CorridorGraph.exits[id] < RoadGraph.JUNCTION_EXITS:
			continue
		var spot := astar.get_point_position(id)
		var half := _road_halves(spot)
		if maxf(half.x, half.y) < CorridorMap.HALF[CorridorMap.Road.AVENIDA]:
			continue
		_sites.append(spot)
		_nodes.append(id)
		_corners.append(Vector3(spot.x + half.x + POLE_GAP, SIDEWALK, spot.z - half.y - POLE_GAP))
	_served.resize(_sites.size())


## Media calzada de la vía norte-sur (x) y de la este-oeste (y) en un cruce.
static func _road_halves(spot: Vector3) -> Vector2:
	var halves := Vector2.ZERO
	for road in CorridorMap.ROADS:
		if LaneRoute._on_road(road, spot):
			var half: float = CorridorMap.HALF[road[4]]
			if road[0] == CorridorMap.NS:
				halves.x = maxf(halves.x, half)
			else:
				halves.y = maxf(halves.y, half)
	return halves


## Muda el semáforo más lejano al cruce libre más cercano. false: no compensa.
func _relocate_farthest(focus: Vector3) -> bool:
	var far := 0
	var far_sq := -1.0
	for i in _lights.size():
		var dist := _sites[_site_of[i]].distance_squared_to(focus)
		if dist > far_sq:
			far_sq = dist
			far = i
	var near := -1
	var near_sq := INF
	for site in _sites.size():
		var dist := _sites[site].distance_squared_to(focus)
		if dist < near_sq and _served[site] == 0:
			near_sq = dist
			near = site
	if near < 0 or sqrt(near_sq) + HYSTERESIS >= sqrt(far_sq):
		return false
	_move(far, near)
	return true


func _move(index: int, site: int) -> void:
	_served[_site_of[index]] = 0
	LaneRoute.lights.erase(_nodes[_site_of[index]])
	_served[site] = 1
	_site_of[index] = site
	LaneRoute.lights[_nodes[site]] = _lights[index]
	var spot := _sites[site]
	# Onda verde: cada cruce abre cuando llega quien viene del anterior.
	_lights[index].place(spot, _corners[site], (spot.x + spot.z) / WAVE_SPEED)
