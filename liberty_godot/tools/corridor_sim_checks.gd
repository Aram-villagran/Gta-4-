extends SceneTree
## Simulación viva sobre corridor.tscn, sin ventana: tráfico por carril y sobre el suelo en
## los cuatro sectores, presupuesto de cuerpos, reserva fija, y policía según el país.
## Se corre con --fixed-fps 60, así la física avanza sin esperar al reloj.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const Levels := preload("res://scripts/world/sim_levels.gd")
const SCENE := "res://scenes/world/corridor.tscn"
## Un punto junto a la calle de cada sector, en el orden de CorridorMap.Sector.
const SPOTS: Array[Vector3] = [Vector3(16, 0.95, 5440), Vector3(18, 0.95, 500),
	Vector3(16, 0.95, -3500), Vector3(-400, 0.95, -5800)]
const MAX_BODIES := 90
const SETTLE_FRAMES := 300
const LANE_SLACK := 1.2
## Alturas admitidas del chasis sobre el suelo, del sedán al tráiler.
const RIDE_LOW := 0.4
const RIDE_HIGH := 2.2

var _failures := 0
var _started := false
var _world: Node3D = null
var _director: Node = null
var _police: Node = null
var _wanted: Node = null
var _player: Node3D = null


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	_world = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_world)
	current_scene = _world
	await _frames(30)
	_director = _world.get_node(^"SimDirector")
	_police = _world.get_node(^"PoliceSpawner")
	_wanted = root.get_node(^"WantedManager")
	_player = _world.get_node(^"Player")
	var before := _pool_ids()
	_check(before.size() == 84, "la reserva es de 36 vehículos y 48 peatones: %d" % before.size())
	await _sector(0)
	var burnt := _burn_farthest()
	for sector in range(1, SPOTS.size()):
		await _sector(sector)
	await _pursuit(0, &"mx")
	await _pursuit(3, &"tx")
	_check(is_instance_valid(burnt) and not burnt.is_in_group(&"wrecks") and burnt.is_in_group(&"traffic"),
		"el coche quemado no volvió a la reserva")
	_check(_pool_ids() == before, "la reserva cambió durante la partida")
	print("RESULTADO: %d fallos" % _failures)
	quit(mini(_failures, 1))


## Explota el coche despierto más lejano: tiene que acabar otra vez rodando.
func _burn_farthest() -> Node3D:
	var pick: Node3D = null
	for car in _director.cars:
		if car.visible and car.can_process() and (pick == null or car.global_position.distance_to(
				_player.global_position) > pick.global_position.distance_to(_player.global_position)):
			pick = car
	pick.get_node(^"VehicleHealth")._explode()
	return pick


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FALLO: ", text)


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _pool_ids() -> Array[int]:
	var ids: Array[int] = []
	for body in _director.cars + _director.peds + _police.patrols:
		ids.append(body.get_instance_id())
	return ids


func _travel(sector: int) -> void:
	_player.set(&"velocity", Vector3.ZERO)
	_player.global_position = SPOTS[sector]
	_world.get_node(^"CityStreaming").settle_at(SPOTS[sector])


func _sector(sector: int) -> void:
	_travel(sector)
	var peak := 0
	for _i in 5:
		await _frames(SETTLE_FRAMES / 5)
		peak = maxi(peak, _bodies())
	var awake := 0
	for i in _director.cars.size():
		if _director.car_ring(i) != Levels.Anillo.DORMIDO and not _director.cars[i].is_in_group(&"wrecks"):
			awake += 1
			_car_in_place(_director.cars[i], sector)
	var peds := 0
	for ped in _director.peds:
		peds += int(ped.visible)
	_check(awake >= 8, "sector %d casi sin tráfico: %d" % [sector, awake])
	_check(peds >= 10 or sector == Map.Sector.CARRETERA or sector == Map.Sector.EL_PASO,
		"sector %d casi sin peatones: %d" % [sector, peds])
	_check(peak <= MAX_BODIES, "sector %d con %d cuerpos activos" % [sector, peak])
	print("sector %d: %d autos (%d de física, %d de carril), %d peatones, pico %d cuerpos" % [sector,
		awake, _director.ring_count(Levels.Anillo.FISICA),
		_director.ring_count(Levels.Anillo.CARRIL), peds, peak])


## En recta, sobre el eje de su carril. Al dar vuelta basta con seguir en la calzada.
func _car_in_place(car: Node3D, sector: int) -> void:
	var at := car.global_position
	var off := absf((at - car.route.lane_point()).dot(car.route.right(car.route.heading)))
	var facing := (-car.global_transform.basis.z).dot(car.route.heading)
	var title := "sector %d, %s en %.0v" % [sector, car.name, at]
	if facing > 0.97:
		_check(off <= LANE_SLACK, "%s a %.1f m de su carril" % [title, off])
	else:
		_check(_on_road(at), "%s fuera de la calzada" % title)
	_check(at.y > RIDE_LOW and at.y < RIDE_HIGH, "%s no va sobre el suelo" % title)
	_check(Map.sector_at(at.z) == sector or absf(at.z - SPOTS[sector].z) < 760.0, "%s muy lejos" % title)


func _on_road(at: Vector3) -> bool:
	for road in Map.ROADS:
		if Map.road_rect(road, 1.0).has_point(Vector2(at.x, at.z)):
			return true
	return false


## Cuerpos que se mueven ahora mismo: ni dormidos ni atornillados (postes, piezas sueltas
## guardadas). Los coches congelados sí cuentan, porque avanzan por su carril.
func _bodies() -> int:
	var total := 0
	for kind: String in ["RigidBody3D", "CharacterBody3D"]:
		for body in root.find_children("*", kind, true, false):
			var still: bool = body is RigidBody3D and (body.sleeping \
				or body.freeze and not body.is_in_group(&"vehicles"))
			total += int(body.can_process() and not still)
	return total


func _pursuit(sector: int, country: StringName) -> void:
	# La persecución anterior pudo abatir al jugador: muerto, las estrellas no suben.
	var signals := root.get_node(^"GlobalSignals")
	while signals.is_player_dead:
		await _frames(10)
	_travel(sector)
	await _frames(60)
	_wanted.set_stars(2)
	_check(_wanted.stars == 2, "con dos estrellas pedidas quedan %d (muerto: %s)" % [_wanted.stars, signals.is_player_dead])
	var sent := 0
	var peak := 0
	for _i in 12:
		await _frames(60)
		_wanted.set_stars(2)
		sent = maxi(sent, _police.active_count())
		peak = maxi(peak, _bodies())
	_check(sent == 2, "dos estrellas despachan %d patrullas (%s)" % [sent, country])
	for patrol in _police.patrols:
		if patrol.visible:
			_check(patrol.get_meta(&"country") == country, "patrulla de otro país en %s" % country)
			_check((patrol.get_meta(&"variant") == "tx") == (country == &"tx"), "rótulo equivocado en %s" % country)
	_uniform(country)
	_check(peak <= MAX_BODIES, "persecución %s con %d cuerpos" % [country, peak])
	print("persecución %s: %d patrullas, pico %d cuerpos" % [country, sent, peak])
	_wanted.clear_wanted()


func _uniform(country: StringName) -> void:
	var deployer: GDScript = load("res://scripts/police/officer_deployer.gd")
	var officer: Node3D = deployer.spawn_at(_police, _player, _player.global_position + Vector3(4, 0, 0))
	_check(officer.country == country and officer.get_node(^"Visual").country == country,
		"uniforme equivocado en %s" % country)
	officer.queue_free()
