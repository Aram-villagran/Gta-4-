extends Node3D
## Semáforos de los cruces exteriores: un conjunto fijo que acompaña al jugador.
## Todos se crean al arrancar; después el más lejano se muda al cruce sin
## semáforo más próximo, así que nada se crea ni se destruye en marcha. El
## director solo regula coches a menos de 80 m del jugador, y hasta los 100 m
## todos los cruces tienen el suyo: ningún coche obedece a un semáforo que no
## está a la vista.

const OuterLight := preload("res://scripts/world/outer_traffic_light.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")

## En un círculo de 106 m caben 16 cruces como mucho.
const POOL := 16
## Una mudanza como mucho por revisión: 10 por segundo.
const REFRESH_INTERVAL := 0.1
## Ventaja (m) que debe ofrecer el cruce nuevo para que valga la mudanza.
const HYSTERESIS := 5.0
## Movimiento del jugador (m²) que obliga a revisar de nuevo.
const MOVED_SQ := 1.0
const WATER_MARGIN := 2.0

var _sites := PackedVector3Array()
## Esquina del poste en cada cruce: +1 noreste, -1 suroeste.
var _sides := PackedFloat32Array()
var _served := PackedByteArray()
var _lights: Array[RigidBody3D] = []
## Índice en _sites del cruce que atiende cada semáforo.
var _site_of := PackedInt32Array()
var _timer := 0.0
var _focus := Vector3.INF


func _ready() -> void:
	_collect_sites()
	for i in POOL:
		var light := OuterLight.new()
		light.name = "OuterTrafficLight%d" % i
		add_child(light)
		_lights.append(light)
		_site_of.append(i)
		_move(i, i)
	while _relocate_farthest(AiScheduler.focus_pos()):
		pass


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


## Cruces secos que no tocan el núcleo y tienen acera donde plantar el poste.
func _collect_sites() -> void:
	for crossing in CityConfig.crossings():
		if CityConfig.over_water(crossing, WATER_MARGIN) or _touches_core(crossing):
			continue
		var side := 1.0 if _has_sidewalk(crossing, 1.0) else -1.0
		if side < 0.0 and not _has_sidewalk(crossing, -1.0):
			continue
		_sites.append(crossing)
		_sides.append(side)
	_served.resize(_sites.size())


## Las manzanas del núcleo ya traen sus semáforos (street_destruction.gd).
func _touches_core(crossing: Vector3) -> bool:
	var half := CityConfig.PITCH * 0.5
	for corner: Vector3 in [Vector3(half, 0, half), Vector3(-half, 0, half),
			Vector3(half, 0, -half), Vector3(-half, 0, -half)]:
		var block := CityConfig.chunk_at(crossing + corner)
		if CityConfig.inside_map(crossing + corner) and CityConfig.is_core(block.x, block.y):
			return true
	return false


## ¿Hay manzana construida en la esquina noreste (+1) o suroeste (-1)?
func _has_sidewalk(crossing: Vector3, side: float) -> bool:
	var half := CityConfig.PITCH * 0.5 * side
	var center := crossing + Vector3(half, 0.0, -half)
	var block := CityConfig.chunk_at(center)
	return CityConfig.inside_map(center) and not CityConfig.is_harbor(block.x, block.y)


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
	_served[site] = 1
	_site_of[index] = site
	var crossing := _sites[site]
	# Onda verde: cada cruce abre cuando llega quien viene del anterior a la
	# velocidad de la calle, hacia el este y hacia el sur.
	var delay := (crossing.x - CityConfig.STREET_X0) / RoadGraph.SPEED_EAST_WEST \
		+ (crossing.z - CityConfig.STREET_Z0) / RoadGraph.SPEED_NORTH_SOUTH
	_lights[index].place(crossing, _sides[site], delay)
