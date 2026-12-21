extends Node3D
## Puente entre los choques y explosiones del jugador y la búsqueda policial:
## traduce cada suceso a un ruido de radio proporcional, comprueba una sola vez
## si lo recibe una patrulla o un testigo (distancia y muros) y, si es así,
## mueve la investigación al punto sonoro y suma la amenaza correspondiente.

const AcousticOcclusion := preload("res://scripts/ai/acoustic_occlusion.gd")
const WantedSystem := preload("res://scripts/ai/wanted_system.gd")
const POLICE_GROUPS: Array[StringName] = [&"police", &"police_officers"]
const WITNESS_GROUP := &"pedestrians"

## Cambio de velocidad mínimo (m/s) para que un choque se oiga como delito.
const CRASH_MIN_DELTA_V := 6.0
## Ventana (s) sin volver a lanzar rayos por choques del mismo coche.
const CRASH_COOLDOWN := 0.75
## Radio audible por m/s de choque: 6 m/s ~ 30 m, 24 m/s ~ 120 m.
const CRASH_NOISE_PER_MPS := 5.0
const CRASH_NOISE_MAX := 120.0
## Radio audible por metro de onda expansiva: un cohete (6 m) ~ 120 m.
const BLAST_NOISE_PER_METER := 20.0
const BLAST_NOISE_MAX := 160.0
## Masa destruida equivalente por punto de daño: un coche (200) ~ 400 kg.
const BLAST_MASS_PER_DAMAGE := 2.0
## Alcance de un testigo civil, igual que en WitnessSystem.
const WITNESS_RANGE := 25.0

# El jugador conduce un solo coche a la vez: basta recordar el último.
var _crash_vehicle_id := 0
var _crash_cooldown := 0.0


func _ready() -> void:
	GlobalSignals.vehicle_crash.connect(_on_vehicle_crash)
	GlobalSignals.explosion.connect(_on_explosion)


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
	if _is_heard(at, minf(blast_radius * BLAST_NOISE_PER_METER, BLAST_NOISE_MAX)):
		WantedManager.report_noise(at)
		WantedManager.add_mass_destruction(damage * BLAST_MASS_PER_DAMAGE)


func _is_heard(at: Vector3, radius: float) -> bool:
	return AcousticOcclusion.police_hears(self, at, radius, POLICE_GROUPS) \
		or _witness_hears(at, radius)


## Un civil consciente a menos de WITNESS_RANGE que oye el ruido pese a los muros.
func _witness_hears(at: Vector3, radius: float) -> bool:
	var reach := minf(radius, WITNESS_RANGE)
	var level := WantedSystem.source_level_for_radius(radius)
	var space := get_world_3d().direct_space_state
	var source := at + Vector3.UP * AcousticOcclusion.EAR_HEIGHT
	for ped in AiScheduler.query_nodes(at, reach, WITNESS_GROUP):
		if not _is_conscious(ped):
			continue
		var ear: Vector3 = ped.global_position + Vector3.UP * AcousticOcclusion.EAR_HEIGHT
		var distance := source.distance_to(ear)
		if distance <= reach and WantedSystem.hears(level, distance,
				AcousticOcclusion.occlusion_db(space, source, ear)):
			return true
	return false


func _is_conscious(ped) -> bool:
	if not is_instance_valid(ped) or not ped is Node3D or not ped.is_inside_tree():
		return false
	if not ped.has_method("get_state"):
		return true
	var state: String = ped.get_state()
	return state != "dead" and state != "downed"
