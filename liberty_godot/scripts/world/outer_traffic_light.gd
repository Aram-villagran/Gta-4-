extends "res://scripts/world/traffic_light.gd"
## Semáforo de un cruce de RoadGraph. Enseña sus lentes por las cuatro caras (las
## del otro eje van a los lados) y se puede llevar a otro cruce:
## outer_traffic_light_grid.gd reparte un conjunto fijo entre los cercanos al
## jugador. Los coches lo leen con `is_red_for` desde lane_route.gd.

## Último tramo sin rojo del eje transversal, en ámbar.
const CROSS_AMBER := YELLOW_TIME

var _crossing := Vector3.ZERO
var _cross_lenses: Array[MeshInstance3D] = []
var _shown_cross := -1


func _build_lenses() -> void:
	# Cada lente atraviesa la caja y asoma por las dos caras de su eje.
	_lenses = _add_lens_column(Vector3.ZERO, Vector3(1.0, 1.0, 2.3))
	_cross_lenses = _add_lens_column(Vector3.ZERO, Vector3(2.5, 1.0, 1.0))


## Lleva el semáforo al cruce, entero y con la fase de la onda verde. `corner`
## es el pie del poste en la banqueta y el brazo vuela hacia el cruce.
func place(crossing_point: Vector3, corner: Vector3, wave_delay: float) -> void:
	_crossing = crossing_point
	_broken = false
	freeze = true
	_sensor.set_deferred("monitoring", true)
	global_transform = Transform3D(
		Basis(Vector3.UP, PI if corner.x > crossing_point.x else 0.0), corner)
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


func _apply_lens_phase() -> void:
	super()
	var lit := _lens_for(cross_phase())
	if lit == _shown_cross:
		return
	_shown_cross = lit
	_light_lens(_cross_lenses, lit)
