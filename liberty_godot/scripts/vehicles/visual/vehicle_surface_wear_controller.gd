class_name VehicleSurfaceWearController
extends RefCounted

const DIRT_ACCUM_RATE := 0.0045
const WASH_CLEAN_DIRT := 0.02
const SYNC_EPSILON := 0.01

var current_dirt: float = 0.12
var current_district: String = "Centro"
var zone_front: Vector3 = Vector3.ZERO
var zone_rear: Vector3 = Vector3.ZERO
var _pushed_dirt: float = -1.0
var _pushed_front: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _pushed_rear: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _pushed_district: String = ""

func reset_clean() -> void:
	current_dirt = WASH_CLEAN_DIRT
	zone_front = Vector3.ZERO
	zone_rear = Vector3.ZERO

func step_wear(speed_mps: float, district_name: String, delta: float) -> void:
	var dt := clampf(AutomotivePbrMaterialSolver.sanitize_float(delta, 0.016), 0.0, 0.25)
	var spd := maxf(0.0, AutomotivePbrMaterialSolver.sanitize_float(speed_mps, 0.0))
	current_district = district_name
	var target := AutomotivePbrMaterialSolver.district_dirt_target(district_name)
	if spd > 0.5 and current_dirt < target:
		var speed_factor := clampf(spd / 18.0, 0.2, 2.0)
		current_dirt = minf(target, current_dirt + DIRT_ACCUM_RATE * speed_factor * dt)

func set_zone_damages(
	fl: float,
	fc: float,
	fr: float,
	rl: float,
	rc: float,
	rr: float
) -> void:
	zone_front = Vector3(
		clampf(AutomotivePbrMaterialSolver.sanitize_float(fl, 0.0), 0.0, 1.0),
		clampf(AutomotivePbrMaterialSolver.sanitize_float(fc, 0.0), 0.0, 1.0),
		clampf(AutomotivePbrMaterialSolver.sanitize_float(fr, 0.0), 0.0, 1.0)
	)
	zone_rear = Vector3(
		clampf(AutomotivePbrMaterialSolver.sanitize_float(rl, 0.0), 0.0, 1.0),
		clampf(AutomotivePbrMaterialSolver.sanitize_float(rc, 0.0), 0.0, 1.0),
		clampf(AutomotivePbrMaterialSolver.sanitize_float(rr, 0.0), 0.0, 1.0)
	)

## Escribe el estado en los parámetros de instancia de las chapas del coche: el
## material lo comparten todos los del mismo color y no puede llevarlo.
## Devuelve false, sin tocar el shader, si nada ha cambiado.
func apply_to_material(nodes: Array[GeometryInstance3D]) -> bool:
	if nodes.is_empty():
		return false
	var dirty := absf(current_dirt - _pushed_dirt) >= SYNC_EPSILON
	dirty = dirty or zone_front.distance_squared_to(_pushed_front) >= 0.0002
	dirty = dirty or zone_rear.distance_squared_to(_pushed_rear) >= 0.0002
	dirty = dirty or current_district != _pushed_district
	if not dirty:
		return false
	_pushed_dirt = current_dirt
	_pushed_front = zone_front
	_pushed_rear = zone_rear
	_pushed_district = current_district
	var tint := AutomotivePbrMaterialSolver.district_dirt_tint(current_district)
	for node in nodes:
		node.set_instance_shader_parameter(&"u_dirt_amount", current_dirt)
		node.set_instance_shader_parameter(&"u_dirt_color", tint)
		node.set_instance_shader_parameter(&"u_zone_damage_front", zone_front)
		node.set_instance_shader_parameter(&"u_zone_damage_rear", zone_rear)
	return true
