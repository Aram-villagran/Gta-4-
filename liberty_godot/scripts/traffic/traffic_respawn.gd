extends RefCounted
## Recolocación de los coches de la reserva sobre un carril de RoadGraph. No crea
## ni destruye nada: elige un tramo cercano al foco, comprueba que esté libre y
## fuera de la vista, y deja el coche listo para volver a circular.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const CorridorGraph := preload("res://scripts/corridor/corridor_graph.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const LaneRoute := preload("res://scripts/traffic/lane_route.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")

const TRIES := 28
const BAND := 250.0
## Hasta aquí un coche que aparece delante de la cámara se nota.
const POP_DISTANCE := 300.0
const SPACING := 11.0
const HEAVY_SPACING := 20.0
## Reparto por clase de vía: las avenidas llevan más coches que las calles.
const SHARE: Array[float] = [0.25, 0.6, 1.0, 1.0, 1.0]
## Los accesos a los puentes se repiten en la tabla para que haya fila.
const QUEUE_COPIES := 7
const QUEUE_REACH := 200.0
const WreckRecovery := preload("res://scripts/traffic/wreck_recovery.gd")
const META_RETIRED := &"retirado"
const META_RIDE := &"altura_marcha"

## Tramos dirigidos (salida, llegada) repartidos en franjas de 250 m de z.
static var _bands: Array[PackedInt32Array] = []
static var _rng := RandomNumberGenerator.new()


## Marca el coche para que sim_director lo devuelva a la reserva en su próxima
## visita. Lo llama también el deshuesadero al comprar un coche.
static func retire(car: Node3D) -> void:
	car.set_meta(META_RETIRED, true)
	car.visible = false


## Busca sitio para el coche entre `near` y `far` metros del foco. Con cámara,
## además tiene que quedar fuera de la vista. `seed_value` fija el resultado.
static func relocate(car: Node3D, focus: Vector3, near: float, far: float,
		camera: Camera3D, others: Array, seed_value: int) -> bool:
	_index()
	_rng.seed = seed_value
	var astar := RoadGraph.graph()
	var first := _band(focus.z - far)
	var last := _band(focus.z + far)
	for _i in TRIES:
		var edges := _bands[_rng.randi_range(first, last)]
		if edges.is_empty():
			continue
		var pick := _rng.randi_range(0, edges.size() / 2 - 1) * 2
		var a := astar.get_point_position(edges[pick])
		var b := astar.get_point_position(edges[pick + 1])
		var spot := a.lerp(b, _rng.randf())
		if not _in_ring(spot, focus, near, far, camera):
			continue
		var road := LaneRoute._class_between(a, b)
		if not _accepts(car, road):
			continue
		var lane := _rng.randi_range(0, CorridorMap.LANES[road] - 1)
		spot = car.route.place(edges[pick], edges[pick + 1], lane,
			Vector2(spot.x - a.x, spot.z - a.z).length())
		if _is_free(car, spot, road, others):
			_place(car, spot)
			return true
	return false


static func _accepts(car: Node3D, road: int) -> bool:
	if car.route.long:
		return road == CorridorMap.Road.CARRETERA or road == CorridorMap.Road.INTERESTATAL
	return _rng.randf() < SHARE[road]


static func _in_ring(spot: Vector3, focus: Vector3, near: float, far: float,
		camera: Camera3D) -> bool:
	var distance := Vector2(spot.x - focus.x, spot.z - focus.z).length()
	if distance < near or distance > far:
		return false
	return camera == null or distance > POP_DISTANCE or not camera.is_position_in_frustum(spot)


static func _is_free(car: Node3D, spot: Vector3, road: int, others: Array) -> bool:
	var room := HEAVY_SPACING if car.route.long else SPACING
	if road == CorridorMap.Road.CARRETERA or road == CorridorMap.Road.INTERESTATAL:
		room += SPACING
	for other in others:
		if other != car and is_instance_valid(other) and other.visible \
				and absf(other.global_position.z - spot.z) < room \
				and absf(other.global_position.x - spot.x) < room:
			return false
	return true


## Deja el coche en su carril, ya en marcha, reparado y con la IA en limpio.
static func _place(car: Node3D, spot: Vector3) -> void:
	for mark in [META_RETIRED, VehicleAccess.PARKED]:
		if car.has_meta(mark):
			car.remove_meta(mark)
	for group in [&"wrecks", &"player_vehicle"]:
		if car.is_in_group(group):
			car.remove_from_group(group)
	spot.y = car.get_meta(META_RIDE, 0.9)
	car.global_transform = Transform3D(Basis.looking_at(car.route.heading), spot)
	car.linear_velocity = car.route.heading * car.route.cruise
	car.angular_velocity = Vector3.ZERO
	car._state = "drive"
	car._panic_timer = 0.0
	car._throttle = 0.0
	car._braking = false
	car.visible = true
	car.reset_physics_interpolation()
	# Recién recolocado no ha chocado: el salto de velocidad no es un impacto.
	if car._extras != null and car._extras.has_method("reset_impact"):
		car._extras.reset_impact()
	WreckRecovery.restore(car)
	car.add_to_group(&"traffic")


static func _band(z: float) -> int:
	return clampi(floori((z - CorridorMap.Z_NORTH) / BAND), 0, _bands.size() - 1)


static func _index() -> void:
	if not _bands.is_empty():
		return
	_bands.resize(ceili((CorridorMap.Z_SOUTH - CorridorMap.Z_NORTH) / BAND))
	var astar := RoadGraph.graph()
	for a in astar.get_point_count():
		var start := astar.get_point_position(a)
		for b in astar.get_point_connections(a):
			var end := astar.get_point_position(b)
			var queue := absf(start.z - CorridorMap.Z_BORDER) < QUEUE_REACH \
				and absf(end.x - start.x) < 1.0 and start.x > -1.0 and start.x < 201.0
			for _copy in QUEUE_COPIES if queue else 1:
				_bands[_band((start.z + end.z) * 0.5)].append_array([a, b])
