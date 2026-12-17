extends RefCounted
## Utilidades de navegación del tráfico sobre la cuadrícula compartida de
## city_config.gd: waypoints en cruces de toda la ciudad, detección de cruce
## cercano, búsqueda de un punto libre para reciclar vehículos y avance por
## datos (arista dirigida + velocidad) cuando el coche sale de los chunks
## activos.

const RoadGraph := preload("res://scripts/world/road_graph.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const TURN_DISTANCE := 12.0
## Margen de seguridad alrededor de la lámina del puerto, que no tiene suelo.
const WATER_MARGIN := 2.0
## Rumbos alternativos que se prueban antes de quedarse en el cruce actual.
const NEXT_ATTEMPTS := 4
## Pasos de la caminata aleatoria por el grafo con la que se elige el waypoint.
const WAYPOINT_STEPS_MIN := 2
const WAYPOINT_STEPS_MAX := 4
## Anillo de búsqueda alrededor del waypoint para colocar un vehículo libre.
const SPAWN_MIN := 30.0
const SPAWN_MAX := 60.0
## Desvío lateral máximo para no soltar el coche justo sobre la línea central.
const SPAWN_LANE_JITTER := 2.0
## Semilla fija de la caminata aleatoria de waypoints (configurable: quien
## necesite otro recorrido puede fijar otra semilla para toda la simulación).
static var waypoint_seed := 20261217


## Waypoint de ruta: un cruce seco de la ciudad a dos o cuatro manzanas del
## vehículo. La caminata por aristas dirigidas solo acepta tramos que no tocan
## la bahía, y arranca en el cruce seco más cercano si el coche está en el
## muelle.
static func pick_waypoint(from: Vector3) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(from) ^ waypoint_seed
	var headings: Array[Vector3] = [
		Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0)]
	var heading: Vector3 = headings[rng.randi_range(0, headings.size() - 1)]
	var point := _nearest_dry_crossing(from)
	var previous := Vector3.INF
	for _step in rng.randi_range(WAYPOINT_STEPS_MIN, WAYPOINT_STEPS_MAX):
		var next := _dry_next_crossing(point, heading, previous)
		if next.distance_to(point) < 0.5:
			break
		previous = point
		point = next
	return point


## Cruce más cercano que no queda sobre la bahía; en el muelle descarta los
## cruces del agua, que no tienen suelo.
static func _nearest_dry_crossing(point: Vector3) -> Vector3:
	var nearest := RoadGraph.nearest_crossing(point)
	if not CityConfig.over_water(nearest, WATER_MARGIN):
		return nearest
	var flat := Vector3(point.x, CityConfig.ROAD_Y, point.z)
	var best := nearest
	var best_dist := INF
	for crossing in RoadGraph.crossings():
		if CityConfig.over_water(crossing, WATER_MARGIN):
			continue
		var dist := crossing.distance_to(flat)
		if dist < best_dist:
			best_dist = dist
			best = crossing
	return best


## Siguiente cruce seco al que se llega en línea recta. Prueba el rumbo pedido
## y giros de 90°; si ninguno sirve (nodo aislado o tramo mojado), se queda en
## el cruce actual.
static func _dry_next_crossing(point: Vector3, heading: Vector3,
		previous: Vector3) -> Vector3:
	for turn in NEXT_ATTEMPTS:
		var turned := heading.rotated(Vector3.UP, float(turn) * PI * 0.5)
		var next := RoadGraph.next_crossing(point, turned, previous)
		if next.distance_to(point) < 0.5:
			continue
		if CityConfig.over_water(next, WATER_MARGIN):
			continue
		if _segment_over_water(point, next):
			continue
		return next
	return point


## ¿El tramo recto entre dos cruces toca la bahía? Las calles siguen los ejes,
## así que comparar la caja envolvente con el rectángulo del agua basta.
static func _segment_over_water(a: Vector3, b: Vector3) -> bool:
	return maxf(a.x, b.x) >= CityConfig.HARBOR_WATER_X - WATER_MARGIN \
		and minf(a.x, b.x) <= CityConfig.HARBOR_MAX_X + WATER_MARGIN \
		and maxf(a.z, b.z) >= -CityConfig.HARBOR_HALF_Z - WATER_MARGIN \
		and minf(a.z, b.z) <= CityConfig.HARBOR_HALF_Z + WATER_MARGIN


## ¿El punto cae sobre un cruce de la ciudad dentro del radio de giro?
static func near_intersection(position3: Vector3) -> bool:
	return RoadGraph.near_crossing(position3, TURN_DISTANCE)


## Hueco libre cerca de un waypoint. La muestra se ajusta al cruce más próximo
## para que el coche siempre aparezca sobre el asfalto de la cuadrícula.
static func find_spawn(space_state: PhysicsDirectSpaceState3D,
		waypoint: Vector3) -> Vector3:
	for _attempt in 12:
		var angle := randf_range(-PI, PI)
		var dist := randf_range(SPAWN_MIN, SPAWN_MAX)
		var sample := waypoint + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var pos := RoadGraph.nearest_crossing(sample)
		if CityConfig.over_water(pos, WATER_MARGIN):
			continue
		if pos.distance_to(waypoint) < SPAWN_MIN * 0.5:
			continue
		pos += Vector3(randf_range(-SPAWN_LANE_JITTER, SPAWN_LANE_JITTER), 0.0,
			randf_range(-SPAWN_LANE_JITTER, SPAWN_LANE_JITTER))
		var query := PhysicsRayQueryParameters3D.create(
			pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			return result.position + Vector3(0, 1.0, 0)
	return Vector3.ZERO


## Estado mínimo de un vehículo simulado solo con datos: arista dirigida
## actual (`from` → `to`), avance 0..1 sobre ella, velocidad permitida y
## posición resultante. Sirve para que el tráfico fuera de los chunks activos
## siga circulando sin física; el reciclado a 180 m sigue siendo la red de
## seguridad.
static func edge_state(position3: Vector3, heading: Vector3) -> Dictionary:
	var from := _nearest_dry_crossing(position3)
	var forward := Vector3(heading.x, 0.0, heading.z)
	if forward.length() < 0.01:
		forward = Vector3(0.0, 0.0, -1.0)
	forward = forward.normalized()
	var to := RoadGraph.next_crossing(from, forward)
	return _state_between(from, to, position3)


## Avanza un estado de `edge_state` la distancia que marca la velocidad
## permitida. Al llegar a un cruce sigue recto si puede; si no, gira y solo da
## media vuelta cuando no queda otra salida.
static func advance_edge_state(state: Dictionary, delta: float) -> Dictionary:
	var from := _nearest_dry_crossing(
		Vector3(state.get("from", Vector3.ZERO)))
	var to: Vector3 = state.get("to", Vector3.ZERO)
	var progress := float(state.get("progress", 0.0))
	var speed := float(state.get("speed", 0.0))
	var time_left := delta
	var steps := 0
	while time_left > 0.0 and steps < 64:
		steps += 1
		var span := from.distance_to(to)
		if span < 0.01 or speed <= 0.0:
			speed = 0.0
			break
		var remaining := (1.0 - progress) * span
		var time_to_end := remaining / speed
		if time_left < time_to_end:
			progress += speed * time_left / span
			time_left = 0.0
			break
		time_left -= time_to_end
		var next := RoadGraph.next_crossing(to, (to - from) / span, from)
		if next.distance_to(to) < 0.01:
			progress = 1.0
			speed = 0.0
			break
		from = to
		to = next
		progress = 0.0
		speed = RoadGraph.edge_speed(from, to)
	var span := from.distance_to(to)
	return {
		"from": from,
		"to": to,
		"progress": progress,
		"speed": speed,
		"position": from.lerp(to, progress),
		"heading": (to - from).normalized() if span > 0.01 else Vector3.ZERO,
	}


static func _state_between(from: Vector3, to: Vector3,
		position3: Vector3) -> Dictionary:
	var span := from.distance_to(to)
	var speed := RoadGraph.edge_speed(from, to)
	var progress := 0.0
	if span > 0.01:
		var direction := (to - from) / span
		progress = clampf((position3 - from).dot(direction) / span, 0.0, 1.0)
	return {
		"from": from,
		"to": to,
		"progress": progress,
		"speed": speed,
		"position": from.lerp(to, progress),
		"heading": (to - from).normalized() if span > 0.01 else Vector3.ZERO,
	}
