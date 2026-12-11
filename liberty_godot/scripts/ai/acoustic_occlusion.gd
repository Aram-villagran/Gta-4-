extends RefCounted
## Escucha policial con oclusión: el radio nominal de un arma se traduce a un
## nivel L0 (dB) y cada unidad cercana lo recibe atenuado por distancia y por
## muros: L = L0 - 20 log10(d/d0) - sum(dL_occ). Un rayo por unidad candidata;
## la consulta de rayo se reutiliza (solo se mueven sus extremos).

const WantedSystem := preload("res://scripts/ai/wanted_system.gd")
const LOS_MASK := 1
## Un impacto a menos de esto del oyente cuenta como el propio oyente.
const REACH_SLACK := 2.0
const EAR_HEIGHT := 1.5

static var _query: PhysicsRayQueryParameters3D = null


## Pérdida de oclusión (dB) entre la fuente y el oyente: un muro o ninguno.
static func occlusion_db(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	if space == null:
		return 0.0
	if _query == null:
		_query = PhysicsRayQueryParameters3D.create(from, to, LOS_MASK)
	_query.from = from
	_query.to = to
	var hit := space.intersect_ray(_query)
	if hit.is_empty() or to.distance_to(hit["position"]) < REACH_SLACK:
		return 0.0
	return WantedSystem.WALL_DB


## ¿Alguna unidad de `groups` oye un ruido de radio nominal `radius`?
static func police_hears(origin: Node3D, position: Vector3, radius: float, groups: Array) -> bool:
	if origin == null or not origin.is_inside_tree():
		return false
	var l0 := WantedSystem.source_level_for_radius(radius)
	var space := origin.get_world_3d().direct_space_state
	var src := position + Vector3.UP * EAR_HEIGHT
	for group_name in groups:
		for unit in AiScheduler.query_nodes(position, radius + 8.0, group_name):
			if not is_instance_valid(unit) or not unit is Node3D:
				continue
			var ear: Vector3 = (unit as Node3D).global_position + Vector3.UP * EAR_HEIGHT
			var d := src.distance_to(ear)
			if d > radius:
				continue
			if WantedSystem.hears(l0, d, occlusion_db(space, src, ear)):
				return true
	return false
