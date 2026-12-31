extends Node3D
## Reparte la reserva fija de coches y peatones entre los anillos de SimLevels.
## Cada tick visita un tercio de la lista (20 Hz por entidad). De cerca manda el
## script de cada uno. En el anillo visual el coche sale del servidor de física y
## lo mueve este nodo a 5 Hz. Más lejos se recoloca cerca del jugador o duerme.
## La reserva la entrega world_spawner.gd: aquí no se crea ni se libera nada.

const Niveles := preload("res://scripts/world/sim_levels.gd")
const Respawn := preload("res://scripts/traffic/traffic_respawn.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const PhysicsBubble := preload("res://scripts/vehicle/physics_bubble.gd")

const SLICES := 3
const STEP := SLICES / 60.0
## Visitas entre decisiones del anillo visual: 20 Hz / 4 = 5 Hz.
## Los dormidos esperan bajo el suelo: ni se suben ni se les habla.
const BELOW := -60.0
const VISUAL_EVERY := 4
## Coches que se intentan mantener dentro del anillo de carril.
const NEAR_TARGET := 24
const SPAWN_NEAR := 110.0
const SPAWN_FAR := 420.0
## Tras un salto del foco se rellena también delante de la cámara.
const JUMP := 200.0
const FILL_TIME := 1.0
const FILL_NEAR := 25.0
## Un coche parado este tiempo sin que nadie lo vea se da por atascado.
const STUCK_TIME := 40.0
const LightFrame := preload("res://scripts/core/light_frame.gd")
const RECYCLE_PAUSE := 0.3
## Sin sitio libre, espera antes de volver a buscar: cada búsqueda cuesta casi 1 ms.
const RETRY_PAUSE := 0.1
## A partir de aquí el peatón avanza en una de cada dos visitas (10 Hz).
const PED_HALF_RATE := 100.0
const PED_RETRY := 1.0
## Hueco para lo que aparece sin avisar: piezas sueltas, figurantes de una escena.
const SPARE := 4

var cars: Array = []
var peds: Array = []

var _car_ring := PackedInt32Array()
var _car_still := PackedFloat32Array()
var _ped_ring := PackedInt32Array()
var _visits := PackedInt32Array()
var _generation := 0
var _owed := 0
var _tick := 0
var _focus := Vector3.INF
var _camera: Camera3D = null
var _fill := FILL_TIME
var _pause := 0.0
var _near := 0
## Policía en la calle: por cada uno descansa un peatón, para no pasar de 90 cuerpos.
var _guests := SPARE
## Una sola recolocación cara (coche o peatón) por tick.
var _budget := 0


## Entrega de la reserva, ya dentro del árbol. Empieza dormida.
func adopt(car_pool: Array, ped_pool: Array) -> void:
	cars = car_pool
	peds = ped_pool
	_car_ring.resize(cars.size())
	_car_still.resize(cars.size())
	_visits.resize(cars.size())
	_ped_ring.resize(peds.size())
	_car_ring.fill(-1)
	_ped_ring.fill(-1)
	for i in cars.size():
		_set_car_ring(i, Niveles.Anillo.DORMIDO)
	for i in peds.size():
		_set_ped_ring(i, Niveles.Anillo.DORMIDO)


## Recuento por anillo, para el HUD de rendimiento y las pruebas.
func ring_count(ring: int) -> int:
	return _car_ring.count(ring)


func car_ring(index: int) -> int:
	return _car_ring[index]


## Un paso por tick, en un cuadro sin física. Si no llega ninguno se hace aquí.
func _physics_process(delta: float) -> void:
	_owed += 1
	if _owed > 2:
		_owed -= 1
		_step(delta)


func _process(_delta: float) -> void:
	if _owed > 0 and LightFrame.now():
		_owed -= 1
		_step(1.0 / Engine.physics_ticks_per_second)


func _step(delta: float) -> void:
	if not AiScheduler.has_focus():
		return
	_tick += 1
	_track_focus(delta)
	_budget = 1
	if _tick % SLICES == 0:
		_guests = SPARE + get_tree().get_node_count_in_group(&"police") \
			+ get_tree().get_node_count_in_group(&"police_officers")
	_near = _car_ring.count(Niveles.Anillo.FISICA) + _car_ring.count(Niveles.Anillo.CARRIL)
	for i in range(_tick % SLICES, cars.size(), SLICES):
		_visit_car(i)
	for i in range(_tick % SLICES, peds.size(), SLICES):
		_visit_ped(i)
	# De los que solo son imagen, los que se ven avanzan a 30 Hz: a más de 250 m
	# el paso no llega a un píxel.
	for i in range(_tick % 2, cars.size(), 2):
		if _car_ring[i] == Niveles.Anillo.VISUAL and cars[i].watched:
			cars[i].far_glide(delta * 2.0)


func _track_focus(delta: float) -> void:
	var focus := AiScheduler.focus_pos()
	if focus.distance_to(_focus) > JUMP:
		_fill = FILL_TIME
	_focus = focus
	_fill = maxf(_fill - delta, 0.0)
	_pause = maxf(_pause - delta, 0.0)
	_camera = get_viewport().get_camera_3d()


func _visit_car(i: int) -> void:
	var car = cars[i]
	if not is_instance_valid(car):
		_car_ring[i] = -1
		return
	var distance := _flat_distance(car)
	car.watched = _seen(car)
	if _is_taken(car, distance):
		if _car_ring[i] != Niveles.Anillo.FISICA:
			_set_car_ring(i, Niveles.Anillo.FISICA)
		return
	var ring := Niveles.ring_for(distance, _car_ring[i])
	if _car_ring[i] == Niveles.Anillo.DORMIDO or ring == Niveles.Anillo.DORMIDO \
			or car.has_meta(Respawn.META_RETIRED) or car.is_in_group(&"wrecks") or _is_spare(i, ring):
		_recycle_car(i, ring)
		return
	if ring != _car_ring[i]:
		_set_car_ring(i, ring)
	if ring == Niveles.Anillo.VISUAL:
		_visits[i] += 1
		if _visits[i] % VISUAL_EVERY == 0:
			car.far_step(STEP * VISUAL_EVERY)
			if not car.watched:
				car.far_glide(STEP * VISUAL_EVERY)


## Coche del jugador, aparcado por él (mientras ande cerca) o fijado por una
## misión o por una prueba.
func _is_taken(car, distance: float) -> bool:
	return car.controlled or car.has_meta(&"force_rigid") or car.is_in_group(&"wrecks") \
		and not car.has_meta(Respawn.META_RETIRED) and not _is_cold_wreck(car, distance) \
		or (car.has_meta(VehicleAccess.PARKED) and distance < Niveles.RADIO[2])


func _is_cold_wreck(car, distance: float) -> bool:
	return Respawn.WreckRecovery.is_cold(car, distance) and not car.watched


## Sobra donde está: lejos cuando faltan coches cerca, o atascado sin testigos.
func _is_spare(i: int, ring: int) -> bool:
	if ring == Niveles.Anillo.VISUAL:
		return _near < NEAR_TARGET and _pause <= 0.0 and not cars[i].watched
	_car_still[i] = _car_still[i] + STEP if cars[i].linear_velocity.length_squared() < 0.25 else 0.0
	return _car_still[i] > STUCK_TIME and not cars[i].watched


func _recycle_car(i: int, ring: int) -> void:
	var filling := _fill > 0.0
	if not filling and (_budget <= 0 or _pause > 0.0):
		return
	_budget -= 1
	_pause = RETRY_PAUSE
	_generation += 1
	# Mismo hueco, misma zona y misma vuelta dan siempre el mismo coche y carril.
	var seed_value := hash(Vector3i(i, floori(_focus.z / Niveles.RADIO[1]), _generation))
	if Respawn.relocate(cars[i], _focus, FILL_NEAR if filling else SPAWN_NEAR,
			Niveles.RADIO[1] if filling else SPAWN_FAR, null if filling else _camera, cars, seed_value):
		_pause = RECYCLE_PAUSE
		_car_still[i] = 0.0
		# Fuera del espacio y dentro otra vez: el salto no debe contar como velocidad.
		cars[i].process_mode = Node.PROCESS_MODE_DISABLED
		_set_car_ring(i, Niveles.ring_for(_flat_distance(cars[i]), 0))
	elif ring == Niveles.Anillo.DORMIDO or cars[i].has_meta(Respawn.META_RETIRED):
		_set_car_ring(i, Niveles.Anillo.DORMIDO)


func _set_car_ring(i: int, ring: int) -> void:
	var car = cars[i]
	_car_ring[i] = ring
	car.visible = ring != Niveles.Anillo.DORMIDO
	var here: Transform3D = car.global_transform
	if not car.visible:
		here.origin.y = BELOW
	if ring >= Niveles.Anillo.VISUAL:
		var speed := maxf(PhysicsBubble.speed_of(car), 0.0)
		PhysicsBubble.hold(car)
		car.process_mode = Node.PROCESS_MODE_DISABLED
		car.linear_velocity = -here.basis.z * speed
	elif car.process_mode == Node.PROCESS_MODE_DISABLED:
		car.process_mode = Node.PROCESS_MODE_INHERIT
		PhysicsBubble.set_speed(car, car.linear_velocity.length())
	car.global_transform = here
	_set_near_parts(car, ring == Niveles.Anillo.FISICA)


## Motor audible, choques y chapa solo corren junto al jugador: a más de 60 m no
## se oyen ni se ven.
func _set_near_parts(car: Node, near: bool) -> void:
	var sound := car.get_node_or_null(^"VehicleAudio")
	if sound != null:
		sound.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	# El balanceo se apaga solo a 45 m: aquí ya está a cero.
	var chassis := car.get_node_or_null(^"ChassisDynamics")
	if chassis != null:
		chassis.set_physics_process(near)
	var extras := car.get_node_or_null(^"VehicleExtras")
	if extras != null and extras.is_physics_processing() != near:
		extras.set_physics_process(near)
		extras.reset_impact()


func _visit_ped(i: int) -> void:
	var ped = peds[i]
	if not is_instance_valid(ped) or ped.get_parent().is_in_group(&"player"):
		return
	var distance := _flat_distance(ped)
	if i >= peds.size() - _guests and (_ped_ring[i] == Niveles.Anillo.DORMIDO or not _seen(ped)):
		_set_ped_ring(i, Niveles.Anillo.DORMIDO)
		return
	# Quien murió vuelve a la reserva en cuanto su cuerpo se retira.
	var asleep: bool = _ped_ring[i] == Niveles.Anillo.DORMIDO or ped.is_buried()
	if asleep or distance > Niveles.RADIO_PEATON:
		if _fill > 0.0 or (_tick + i) % int(PED_RETRY * 60.0) < SLICES:
			_recycle_ped(i, asleep)
		return
	if ped.get_state() == "dead" or ped.get_state() == "downed":
		return
	var limit := Niveles.RADIO[0] + (Niveles.HISTERESIS if _ped_ring[i] == Niveles.Anillo.FISICA else 0.0)
	var ring := Niveles.Anillo.FISICA if distance < limit else Niveles.Anillo.CARRIL
	if ring != _ped_ring[i]:
		_set_ped_ring(i, ring)
	if ring != Niveles.Anillo.CARRIL:
		return
	if distance < PED_HALF_RATE:
		ped.far_step(STEP, _seen(ped))
	elif (_tick / SLICES + i) % 2 == 0:
		ped.far_step(STEP * 2.0, _seen(ped))


func _recycle_ped(i: int, asleep: bool) -> void:
	if _budget <= 0 and _fill <= 0.0:
		return
	_budget -= 1
	if peds[i].relocate(_focus, null if _fill > 0.0 else _camera):
		_set_ped_ring(i, Niveles.Anillo.CARRIL)
	elif not asleep:
		_set_ped_ring(i, Niveles.Anillo.DORMIDO)


func _set_ped_ring(i: int, ring: int) -> void:
	var ped = peds[i]
	_ped_ring[i] = ring
	ped.visible = ring != Niveles.Anillo.DORMIDO
	ped.process_mode = Node.PROCESS_MODE_INHERIT if ped.visible else Node.PROCESS_MODE_DISABLED
	ped.set_physics_process(ring == Niveles.Anillo.FISICA)
	var animator: Node = ped.get_node_or_null(^"PedAnimator")
	if animator != null:
		animator.set_physics_process(ring == Niveles.Anillo.FISICA)
		if ring != Niveles.Anillo.FISICA: animator.settle()
	# Fuera del anillo de física el paso va a 20 Hz: interpolarlo solo cuesta.
	ped.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT \
		if ring == Niveles.Anillo.FISICA else Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not ped.visible:
		ped.global_position.y = BELOW


func _seen(body: Node3D) -> bool:
	return _camera != null and _camera.is_position_in_frustum(body.global_position)


func _flat_distance(body: Node3D) -> float:
	var offset := body.global_position - _focus
	return Vector2(offset.x, offset.z).length()
