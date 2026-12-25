extends RefCounted
## Lee del juego lo que necesitan las reglas de contact_arc_solver.gd: jugador,
## coche, vehículo prestado, búsqueda y carrera callejera. Sense es siempre el
## mismo objeto y el director lo refresca diez veces por segundo.

const Solver := preload("res://scripts/world/contact_arc_solver.gd")
const NpcInteraction := preload("res://scripts/world/npc_interaction.gd")
const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

var sense := Solver.Sense.new()
var _seen_car = null
var _racing := false


## Al abrir un paso: solo cuenta la carrera que se corra a partir de ahora.
func open_step() -> void:
	_racing = false
	sense.race = Solver.Race.NONE


func read(player, car, lent: VehicleBody3D, kind: int) -> void:
	# Con el coche cuenta el coche: al subir, el jugador aún camina a la puerta.
	sense.position = car.global_position if car != null else player.global_position
	sense.on_foot = car == null and NpcInteraction.player_free(player)
	sense.swimming = player.is_swimming()
	sense.driving = car != null
	sense.speed_kmh = car.linear_velocity.length() * 3.6 if car != null else 0.0
	if car != _seen_car:
		_seen_car = car
		sense.car_class = class_of(car) if car != null else ""
	sense.in_lent_car = car != null and car == lent
	sense.lent_ok = lent != null
	if lent != null:
		sense.lent_health = lent.get_node(^"VehicleHealth").get_health_percent()
	sense.stars = WantedManager.stars
	if kind == Solver.Step.RACE:
		_read_race(player.get_tree().get_first_node_in_group(&"street_race"))


func _read_race(race) -> void:
	if race.is_active():
		_racing = true
	elif _racing:
		sense.race = Solver.Race.WON if race.payout() > 0 else Solver.Race.LOST


static func class_of(car) -> String:
	return VehicleCatalog.resolve(str(car.get(&"vehicle_class")))


## Coche vivo de esa clase más cercano al punto, o null.
## Lee el grupo vivo: la caché por cuadro de AiScheduler no ve el coche de reserva
## que el director acaba de sacar.
static func nearest_of(wanted: String, from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_gap := INF
	var tree := Engine.get_main_loop() as SceneTree
	for node in tree.get_nodes_in_group(&"vehicles"):
		if not is_instance_valid(node) or node.is_in_group(&"wrecks") or class_of(node) != wanted:
			continue
		var gap: float = node.global_position.distance_squared_to(from)
		if gap < best_gap:
			best_gap = gap
			best = node
	return best
