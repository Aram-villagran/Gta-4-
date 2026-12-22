extends RefCounted
## Navegación de peatones extraída de pedestrian_ai.gd: centros de manzana,
## destinos de paseo y aparición sobre una acera libre de obstáculos.

const CityConfig := preload("res://scripts/world/city_config.gd")

const WANDER_RADIUS := 12.0
## Distancia máxima entre el centro de manzana y el punto de aparición.
const SPAWN_RADIUS := 25.0
## Evita aparecer en la manzana del jugador sin vaciarle las de alrededor.
const RECYCLE_MIN_DISTANCE := 25.0


## Centro de una manzana aleatoria del núcleo; la acera es el anillo de 36 m.
static func pick_wander_center() -> Vector3:
	var col := randi_range(CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX)
	var row := randi_range(CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX)
	return CityConfig.block_center(col, row)


## Centro de una manzana aleatoria de toda la ciudad entre RECYCLE_MIN_DISTANCE
## y `reach` del jugador, sin la bahía. Vector3.INF si no hay ninguna a tiro
## (jugador en un interior subterráneo o fuera del mapa).
static func pick_center_near(player_pos: Vector3, reach: float) -> Vector3:
	var home := CityConfig.chunk_at(player_pos)
	var span := ceili(reach / CityConfig.PITCH)
	var picked := Vector3.INF
	var seen := 0
	for col in range(home.x - span, home.x + span + 1):
		for row in range(home.y - span, home.y + span + 1):
			if not CityConfig.in_bounds(col, row) or CityConfig.is_harbor(col, row):
				continue
			var center := CityConfig.block_center(col, row)
			var dist := center.distance_to(player_pos)
			if dist < RECYCLE_MIN_DISTANCE or dist > reach:
				continue
			# Muestreo de reserva: sorteo uniforme sin guardar la lista.
			seen += 1
			if randi() % seen == 0:
				picked = center
	return picked


static func pick_target(center: Vector3) -> Vector3:
	var angle := randf_range(-PI, PI)
	var dist := randf_range(3.0, WANDER_RADIUS)
	var target := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
	target.y = CityConfig.SIDEWALK_HEIGHT + 0.5
	return target


## Busca un punto de acera con un raycast hacia abajo desde 12 posiciones
## alrededor del centro; si ninguno da con la altura de acera, eleva el centro.
static func spawn_on_sidewalk(center: Vector3, world: World3D) -> Vector3:
	var space_state = world.direct_space_state
	for i in 12:
		var angle := randf_range(-PI, PI)
		var dist := randf_range(8.0, SPAWN_RADIUS)
		var pos := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var query := PhysicsRayQueryParameters3D.create(
			pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and absf(result.position.y - CityConfig.SIDEWALK_HEIGHT) < 0.5:
			return result.position + Vector3(0, 1.0, 0)
	return center + Vector3(0, CityConfig.SIDEWALK_HEIGHT + 1.0, 0)
