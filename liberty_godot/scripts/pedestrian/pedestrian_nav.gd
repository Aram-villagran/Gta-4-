extends RefCounted
## Navegación de peatones extraída de pedestrian_ai.gd: centros de manzana,
## destinos de paseo y aparición sobre una acera libre de obstáculos.

const SIDEWALK_HEIGHT := 0.18
const WANDER_RADIUS := 12.0


## Centro de una acera aleatoria del distrito (manzanas de 36 m cada 50 m).
static func pick_wander_center() -> Vector3:
	var col := randi_range(0, 3)
	var row := randi_range(0, 2)
	return Vector3(-75.0 + col * 50.0, 0.0, -50.0 + row * 50.0)


static func pick_target(center: Vector3) -> Vector3:
	var angle := randf_range(-PI, PI)
	var dist := randf_range(3.0, WANDER_RADIUS)
	var target := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
	target.y = SIDEWALK_HEIGHT + 0.5
	return target


## Busca un punto de acera con un raycast hacia abajo desde 12 posiciones
## alrededor del centro; si ninguno da con la altura de acera, eleva el centro.
static func spawn_on_sidewalk(center: Vector3, world: World3D) -> Vector3:
	var space_state = world.direct_space_state
	for i in 12:
		var angle := randf_range(-PI, PI)
		var dist := randf_range(8.0, 25.0)
		var pos := center + Vector3(cos(angle), 0.0, sin(angle)) * dist
		var query := PhysicsRayQueryParameters3D.create(
			pos + Vector3(0, 5, 0), pos + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and absf(result.position.y - SIDEWALK_HEIGHT) < 0.5:
			return result.position + Vector3(0, 1.0, 0)
	return center + Vector3(0, SIDEWALK_HEIGHT + 1.0, 0)
