extends "res://scripts/world/traffic_light.gd"
## Semáforo de un cruce exterior. A diferencia de los del núcleo, enseña sus
## lentes por las cuatro caras (las del otro eje van a los lados), sabe qué
## cruce regula y se puede llevar a otro: outer_traffic_light_grid.gd reparte
## un conjunto fijo entre los cruces cercanos al jugador.

const CityConfig := preload("res://scripts/world/city_config.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const VehicleState := preload("res://scripts/world/sim_vehicle_state.gd")

## El poste va en la acera, a 7,4 m del centro del cruce en cada eje.
const CORNER := 7.4
## El rojo frena desde 40 m del centro hasta la línea de parada, a 11 m. A
## menos de 8 m el coche ya está dentro del cruce: sigue y lo despeja.
const BRAKE_START := 40.0
const STOP_LINE := 11.0
const NO_RETURN := 8.0
## Frenada (m/s²) de la curva: la sigue también el tráfico congelado lejano.
const BRAKE_DECEL := 3.5
## Media calzada: los coches de las calles paralelas no cuentan.
const LANE_REACH := 7.0
## Tramo a cada lado del centro donde rige: cubre los 12 m de la parada a
## ciegas con el margen de una visita del director.
const GUIDE_REACH := 18.0
## Último tramo sin rojo del eje transversal, en ámbar.
const CROSS_AMBER := YELLOW_TIME

var _crossing := Vector3.ZERO
var _cross_materials: Array[StandardMaterial3D] = []
var _shown_cross := -1


func _build_lenses() -> void:
	# Cada lente atraviesa la caja y asoma por las dos caras de su eje.
	_lens_materials = _add_lens_column(Vector3.ZERO, Vector3(1.0, 1.0, 2.3))
	_cross_materials = _add_lens_column(Vector3.ZERO, Vector3(2.5, 1.0, 1.0))


## Lleva el semáforo al cruce, entero y con la fase de la onda verde. `side` es
## +1 en la esquina noreste y -1 en la suroeste, las dos sin farola fija.
func place(crossing: Vector3, side: float, wave_delay: float) -> void:
	_crossing = crossing
	_broken = false
	freeze = true
	_sensor.set_deferred("monitoring", true)
	global_transform = Transform3D(Basis(Vector3.UP, PI if side > 0.0 else 0.0),
		Vector3(crossing.x + CORNER * side, CityConfig.SIDEWALK_HEIGHT, crossing.z - CORNER * side))
	_setup_cycle()
	_phase_offset = -wave_delay
	_shown_lens = -1
	_shown_cross = -1
	_apply_lens_phase()


func crossing() -> Vector3:
	return _crossing


## Fase que ve la calle transversal. Sale de is_red_for() para que la lente y
## la regla que detiene a los coches no puedan contradecirse.
func cross_phase() -> String:
	if is_red_for(global_basis.x):
		return "red"
	if _preempted_phase().is_empty() and phase_time_left() <= CROSS_AMBER:
		return "yellow"
	return "green"


## Aquí manda la luz: el coche pasa de largo en verde y frena en curva hasta la
## línea si está en rojo. Los que ya entraron en el cruce lo despejan.
func regulate(car: Node3D, heading: Vector3) -> float:
	var gap := _crossing - car.global_position
	var ahead := gap.dot(heading)
	if _broken or absf(ahead) > BRAKE_START \
			or absf(gap.x * heading.z - gap.z * heading.x) > LANE_REACH:
		return INF
	_guide(car, heading, ahead)
	if ahead < NO_RETURN or not is_red_for(heading):
		return INF
	var limit := sqrt(2.0 * BRAKE_DECEL * maxf(ahead - STOP_LINE, 0.0))
	limit = limit if limit > 1.0 else 0.0
	VehicleState.imponer_limite(car, limit)
	return limit


## Con semáforo sobra la parada a ciegas de 1,5 s que traffic_vehicle.gd hace en
## los cruces sin señal: se anula y el coche sigue recto por su calle.
func _guide(car: Node3D, heading: Vector3, ahead: float) -> void:
	if car.get("_state") != "drive" or absf(ahead) > GUIDE_REACH:
		return
	car.set("_state_timer", 0.0)
	# turn_planner.gd ya eligió cruce a 24 m: sin borrarlo, pararía y señalaría un giro.
	car.set("_next_waypoint", Vector3.INF)
	if ahead > 0.0:
		car.set("_target_waypoint", RoadGraph.next_crossing(_crossing, heading))


func _apply_lens_phase() -> void:
	super()
	var lit := _lens_for(cross_phase())
	if lit == _shown_cross:
		return
	_shown_cross = lit
	_light_lens(_cross_materials, lit)
