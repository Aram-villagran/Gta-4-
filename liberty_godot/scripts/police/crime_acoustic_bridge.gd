extends Node3D
## Puente entre los choques, explosiones y robos del jugador y la policía:
## traduce cada suceso a un ruido de radio proporcional, comprueba una sola vez
## si lo recibe una patrulla o un testigo (distancia y muros) y, si es así,
## mueve la investigación al punto sonoro y suma la amenaza correspondiente.
## Un robo de coche solo cuenta si lo ve la policía o un peatón que llama al 911.

const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const POLICE_GROUPS: Array[StringName] = [&"police", &"police_officers"]
const WITNESS_GROUPS: Array[StringName] = [&"pedestrians"]

## Cambio de velocidad mínimo (m/s) para que un choque se oiga como delito.
const CRASH_MIN_DELTA_V := 6.0
## Ventana (s) sin volver a lanzar rayos por choques del mismo coche.
const CRASH_COOLDOWN := 0.75
## Radio audible por m/s de choque: 6 m/s ~ 30 m, 24 m/s ~ 120 m.
const CRASH_NOISE_PER_MPS := 5.0
const CRASH_NOISE_MAX := 120.0
## Masa destruida equivalente por punto de daño: un coche (200) ~ 400 kg.
const BLAST_MASS_PER_DAMAGE := 2.0
## Alcance de un testigo civil, igual que en WitnessSystem.
const WITNESS_RANGE := 25.0
## Alcance visual de un agente sobre un robo, igual que en WitnessSystem.
const POLICE_SIGHT := 60.0

# El jugador conduce un solo coche a la vez: basta recordar el último.
var _crash_vehicle_id := 0
var _crash_cooldown := 0.0


func _ready() -> void:
	GlobalSignals.vehicle_crash.connect(_on_vehicle_crash)
	GlobalSignals.explosion.connect(_on_explosion)
	GlobalSignals.theft_attempt.connect(_on_theft_attempt)


func _physics_process(delta: float) -> void:
	_crash_cooldown = maxf(_crash_cooldown - delta, 0.0)


func _on_vehicle_crash(vehicle: VehicleBody3D, delta_v: float) -> void:
	if delta_v < CRASH_MIN_DELTA_V or GlobalSignals.is_player_dead:
		return
	var id := vehicle.get_instance_id()
	if id == _crash_vehicle_id and _crash_cooldown > 0.0:
		return
	_crash_vehicle_id = id
	_crash_cooldown = CRASH_COOLDOWN
	var radius := minf(delta_v * CRASH_NOISE_PER_MPS, CRASH_NOISE_MAX)
	if _is_heard(vehicle.global_position, radius):
		WantedManager.report_noise(vehicle.global_position)
		WantedManager.add_impact(vehicle.mass, delta_v)


func _on_explosion(at: Vector3, blast_radius: float, damage: float) -> void:
	if damage <= 0.0 or not GlobalSignals.explosion_by_player or GlobalSignals.is_player_dead:
		return
	if _is_heard(at, AcousticOcclusion.blast_radius(blast_radius)):
		WantedManager.report_noise(at)
		WantedManager.add_mass_destruction(damage * BLAST_MASS_PER_DAMAGE)


## Robo a la vista de la policía: una estrella como mínimo. Si solo lo ve un
## peatón, llama al 911 y el jugador puede intimidarlo antes de que termine.
func _on_theft_attempt(vehicle) -> void:
	if GlobalSignals.is_player_dead or not is_instance_valid(vehicle) \
			or not vehicle is CollisionObject3D or not vehicle.is_inside_tree():
		return
	var at: Vector3 = vehicle.global_position
	if _nearest_viewer(vehicle, POLICE_GROUPS, POLICE_SIGHT) != null:
		WantedManager.add_crime("vehicle_stolen", str(vehicle.get("vehicle_class")))
		WantedManager.apply_witness_load(at, 0.0, ThreatRules.center_for(1))
		return
	var witness := _nearest_viewer(vehicle, WITNESS_GROUPS, WITNESS_RANGE)
	var calls := get_parent().get_node_or_null("WitnessSystem")
	if witness != null and calls != null:
		calls.report_crime(at, witness, "vehicle_stolen")


## El más cercano de `groups` con el coche a la vista. El dueño que baja a
## pelear no cuenta: ya está resolviendo el robo por su cuenta.
func _nearest_viewer(vehicle: CollisionObject3D, groups: Array[StringName], reach: float) -> Node3D:
	var best: Node3D = null
	var best_distance := reach
	for group_name in groups:
		for node in AiScheduler.query_nodes(vehicle.global_position, reach + 8.0, group_name):
			if not _is_conscious(node) or node.is_in_group("brawlers"):
				continue
			var distance: float = node.global_position.distance_to(vehicle.global_position)
			if distance <= best_distance and _sees(node, vehicle):
				best = node
				best_distance = distance
	return best


func _sees(viewer: Node3D, vehicle: CollisionObject3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		viewer.global_position + Vector3.UP * AcousticOcclusion.EAR_HEIGHT,
		vehicle.global_position + Vector3.UP, AcousticOcclusion.LOS_MASK)
	var ignored: Array[RID] = [vehicle.get_rid()]
	if viewer is CollisionObject3D:
		ignored.append((viewer as CollisionObject3D).get_rid())
	query.exclude = ignored
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_heard(at: Vector3, radius: float) -> bool:
	return AcousticOcclusion.police_hears(self, at, radius, POLICE_GROUPS) \
		or _witness_hears(at, radius)


## Un civil consciente a menos de WITNESS_RANGE que oye el ruido pese a los muros.
func _witness_hears(at: Vector3, radius: float) -> bool:
	var reach := minf(radius, WITNESS_RANGE)
	for ped in AiScheduler.query_nodes(at, reach, WITNESS_GROUPS[0]):
		if _is_conscious(ped) and ped.global_position.distance_to(at) <= reach \
				and AcousticOcclusion.ear_hears(ped, at, radius):
			return true
	return false


func _is_conscious(ped) -> bool:
	if not is_instance_valid(ped) or not ped is Node3D or not ped.is_inside_tree():
		return false
	if not ped.has_method("get_state"):
		return true
	var state: String = ped.get_state()
	return state != "dead" and state != "downed"
