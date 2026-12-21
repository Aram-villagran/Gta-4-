extends RefCounted
## Escucha con oclusión (policía, testigos y peatones): el radio nominal de un arma se traduce a un
## nivel L0 (dB) y cada unidad cercana lo recibe atenuado por distancia y por
## muros: L = L0 - 20 log10(d/d0) - sum(dL_occ). Un rayo por oyente como máximo;
## la consulta de rayo se reutiliza (solo se mueven sus extremos).

const WantedSystem := preload("res://scripts/ai/wanted_system.gd")
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const LOS_MASK := 1
## Un impacto a menos de esto del oyente cuenta como el propio oyente.
const REACH_SLACK := 2.0
const EAR_HEIGHT := 1.5
## Radio audible por metro de onda expansiva: un cohete (6 m) ~ 120 m.
const BLAST_NOISE_PER_METER := 20.0
const BLAST_NOISE_MAX := 160.0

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


static func shot_radius(weapon_type: int) -> float:
	return WeaponDefs.NOISE_RADII[clampi(weapon_type, 0, WeaponDefs.NOISE_RADII.size() - 1)]


static func blast_radius(wave_radius: float) -> float:
	return minf(wave_radius * BLAST_NOISE_PER_METER, BLAST_NOISE_MAX)


## ¿Oye `listener` un ruido de radio nominal `radius`? Solo lanza el rayo cuando
## el resultado depende de si hay un muro en medio.
static func ear_hears(listener: Node3D, position: Vector3, radius: float) -> bool:
	if listener == null or not listener.is_inside_tree():
		return false
	var src := position + Vector3.UP * EAR_HEIGHT
	var ear := listener.global_position + Vector3.UP * EAR_HEIGHT
	var d := src.distance_to(ear)
	if d > radius:
		return false
	var l0 := WantedSystem.source_level_for_radius(radius)
	if WantedSystem.hears(l0, d, WantedSystem.WALL_DB):
		return true
	var space := listener.get_world_3d().direct_space_state
	return WantedSystem.hears(l0, d, occlusion_db(space, src, ear))


## ¿Alguna unidad de `groups` oye un ruido de radio nominal `radius`?
static func police_hears(origin: Node3D, position: Vector3, radius: float, groups: Array) -> bool:
	if origin == null or not origin.is_inside_tree():
		return false
	for group_name in groups:
		for unit in AiScheduler.query_nodes(position, radius + 8.0, group_name):
			if is_instance_valid(unit) and unit is Node3D and ear_hears(unit, position, radius):
				return true
	return false
