extends Node
## Ciclo de vida de coches, ragdolls y efectos fuera del streaming: nada se daña por
## congelarlo o recolocarlo, y los efectos se liberan aunque muera quien los creó.
## Hallazgos en docs/architecture_stability_audit.md.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const RagdollRest := preload("res://scripts/pedestrian/ragdoll_rest.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const ACCESS_PATH := "res://scripts/vehicle/vehicle_access.gd"
const ROADBLOCK_PATH := "res://scripts/police/roadblock.gd"
const TICK := 1.0 / 60.0
## Fuera del mapa: ni el director ni la burbuja gestionan estos coches.
const YARD := Vector3(760.0, 1.0, 700.0)

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _traffic := TrafficFreeze.new()
var _access: GDScript = null
var _player: Node3D = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started:
		return
	_started = true
	_access = load(ACCESS_PATH)
	_player = _tree.get_first_node_in_group("player")
	_traffic.freeze(_tree)
	_check_ragdoll_bleed()
	_check_frozen_car()
	_check_parking_brake()
	await _check_orphan_effects()
	await _check_water()
	await _check_garage()
	_traffic.thaw()
	_done = true


func _car(at: Vector3) -> VehicleBody3D:
	var car: VehicleBody3D = load(FACTORY_PATH).create("sedan")
	_district.add_child(car)
	car.global_position = at
	return car


func _frames(count: int) -> void:
	for _i in count:
		await _tree.physics_frame


## La cabeza que gira contra el suelo se frena. El hueso que aún vuela, no.
func _check_ragdoll_bleed() -> void:
	var rest = RagdollRest.new()
	var resting := PhysicalBone3D.new()
	var flying := PhysicalBone3D.new()
	for bone in [resting, flying]:
		bone.angular_damp = 1.5
		rest.bones.append(bone)
	resting.angular_velocity = Vector3(0.0, 6.0, 0.0)
	flying.linear_velocity = Vector3(4.0, 0.0, 0.0)
	rest._age = RagdollRest.BLEED_FROM + RagdollRest.BLEED_TIME
	rest._physics_process(0.0)
	_check.call(is_equal_approx(resting.angular_damp, RagdollRest.REST_DAMP) \
		and is_equal_approx(flying.angular_damp, 1.5),
		"ciclo de vida: el ragdoll apoyado disipa el giro y el que vuela conserva el suyo")
	for node in [rest, resting, flying]:
		node.free()


func _check_frozen_car() -> void:
	var car := _car(YARD)
	var extras := car.get_node("VehicleExtras")
	car.freeze = true
	for speed in [20.0, 0.0, 210.0]:
		car.linear_velocity = Vector3(speed, 0.0, 0.0)
		extras._physics_process(TICK)
	_access.take(car)
	car.linear_velocity = Vector3.ZERO
	extras._physics_process(TICK)
	_check.call(extras.detached_parts() == 0, "ciclo de vida: mover un coche congelado no le arranca piezas")
	_check.call(not car.freeze, "ciclo de vida: tomar el volante descongela el coche guardado en el refugio")
	car.free()


## El freno del motor físico oscila y no llega a cero: a baja rapidez se sujeta.
func _check_parking_brake() -> void:
	var car := _car(YARD)
	_access.release(car)
	car.linear_velocity = Vector3(0.0, -0.2, 0.8)
	_access.parked(car, null, 180.0)
	var held := car.linear_velocity
	car.linear_velocity = Vector3(0.0, 0.0, 6.0)
	_access.parked(car, null, 180.0)
	_check.call(held.is_equal_approx(Vector3(0.0, -0.2, 0.0)) and car.linear_velocity.z > 5.9,
		"ciclo de vida: el coche aparcado no repta y un golpe aún lo mueve")
	car.free()


## La luz y el trazo cuelgan de la raíz: deben irse aunque su autor desaparezca.
func _check_orphan_effects() -> void:
	var block = load(ROADBLOCK_PATH).new()
	_district.add_child(block)
	block.global_position = YARD
	block.finish_now()
	var fixed := true
	var race := _district.get_node("Slice7World").find_child("StreetRace", true, false)
	for car in block._cruisers + race.racers():
		fixed = fixed and car.freeze and not car.is_physics_processing() \
			and not car.is_in_group("traffic") and not _access.can_board(car)
	_check.call(fixed and block.cruiser_count() == 2 and race.racer_count() == 3,
		"ciclo de vida: parrilla y control policial siguen fijos, sin IA ni abordaje")
	var before := _tree.root.get_child_count()
	var car := _car(YARD)
	car.get_node("VehicleHealth")._spawn_explosion_visual(YARD)
	block._officers[0]._spawn_shot_tracer(YARD, YARD + Vector3.UP)
	var effects := _tree.root.get_children().slice(before)
	car.free()
	block.free()
	await _tree.create_timer(3.0).timeout
	_check.call(effects.size() == 3 and effects.all(func(node) -> bool: return not is_instance_valid(node)),
		"ciclo de vida: luz, humo y trazo se liberan sin su autor (%d nodos)" % effects.size())


## El chorro apaga el coche sin destruirlo con su propio empuje.
func _check_water() -> void:
	var car := _car(YARD)
	car.set_physics_process(false)  # a más de 180 m del jugador, su IA lo recicla y se lo lleva de debajo del chorro
	var health := car.get_node("VehicleHealth")
	health.take_damage(health.max_health - 20.0, Vector3.ZERO, false)
	var truck: Node3D = _district.get_node("EmergencyServices").dispatch_fire_truck(car)
	health._toggle_effects()  # el fuego prende en _process, que aquí podría no haber corrido
	await _frames(2)
	truck.set_physics_process(false)
	truck.global_position = car.global_position + Vector3(0.0, 0.0, 3.0)
	truck.rotation = Vector3.ZERO
	await _frames(1)
	var burning: bool = health.is_burning()
	var pushed: int = truck.spray_once()
	await _frames(5)
	_check.call(burning and pushed > 0 and not health.is_burning() and health.health >= 35.0,
		"ciclo de vida: el agua apaga el coche y no lo daña (salud %.0f)" % health.health)
	truck.free()
	car.free()


## Entrar al taller al volante deja al jugador dentro y a pie, sin coche fantasma.
func _check_garage() -> void:
	var home := _player.global_transform
	var world := _district.get_node("Slice7World")
	var garage := world.get_node("ModGarage")
	var car := _car(garage.door_position())
	_district._enter_vehicle(car)
	_player.get_node("VehicleBoarding")._finalizar_entrada()
	_player.global_position = car.global_position
	world.get_node("InteractHub")._stamp = -1000
	_district._toggle_action()
	await _frames(4)
	_check.call(garage.inside() and _player.global_position.y < -150.0 and _player.active \
		and _district._vehicle == null and not car.is_in_group("player_vehicle") \
		and car.has_meta(_access.PARKED) and car.global_position.distance_to(garage.door_position()) < 4.0,
		"ciclo de vida: el taller suelta el coche y el asiento no arrastra al jugador")
	_tree.root.get_node("GlobalSignals").emit_player_respawned()
	_check.call(not garage.inside(), "ciclo de vida: reaparecer cierra el interior del taller")
	_player.global_position = car.global_position + Vector3(3.0, 0.0, 0.0)
	_district._enter_vehicle(car)
	_player.get_node("VehicleBoarding")._finalizar_entrada()
	_player.revive()
	_tree.root.get_node("GlobalSignals").emit_player_respawned()
	_check.call(_district._vehicle == null and not _player.get_node("VehicleBoarding").driving(),
		"ciclo de vida: reaparecer tras morir al volante suelta el coche")
	_player.global_transform = home
	car.free()
