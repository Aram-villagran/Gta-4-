extends RefCounted
## Asistencia física para subir banquetas bajas (<= 0.22 m) con acelerador a
## baja/media velocidad: eleva con suavidad el eje delantero y acompaña el
## avance sin lanzar el vehículo ni alterar la conducción en calzada plana.

const MxDifferentialTuning := preload("res://scripts/vehicle/mx_differential_tuning.gd")
const MAX_STEP_HEIGHT := 0.22
const MIN_STEP_HEIGHT := 0.04
const MIN_SPEED := 0.2
const MAX_SPEED := 7.0
const LOW_PROBE := 0.07
const FACE_PROBE := 0.75
const FACE_LIMIT := -0.55
const TOP_AHEAD := 0.24
const LIFT_ACCEL := 14.0
const PUSH_ACCEL := 3.0
const MAX_LIFT_SPEED := 1.25
const MAX_ASSIST_TIME := 0.9
const ASSIST_FADE := 4.0
# Morro más bajo que el bordillo: topa 1.2 m antes que la rueda y deja el coche
# clavado, así que se mira más lejos y se ayuda también desde parado. En diagonal
# topa la esquina antes todavía, por eso acepta caras hasta unos 70°.
const LOW_NOSE_PROBE := 1.8
const LOW_NOSE_FACE := -0.35
const LOW_NOSE_GROUND := 1.2
const LOW_NOSE_SPEED := -0.5

# Consulta reutilizada: crear una por rayo asignaría memoria en cada tick.
var _query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
var _excluded := RID()
var _active_time := 0.0
var _strength := 1.0
var _face_probe := FACE_PROBE
var _face_limit := FACE_LIMIT
var _ground_reach := 0.8
var _min_speed := MIN_SPEED


## Ayuda de morro bajo según el arquetipo, una sola vez. El sedán propio no declara
## clase y conserva su comportamiento.
func configure(vehicle_class) -> void:
	if vehicle_class == null:
		return
	var strength := float(MxDifferentialTuning.profile_for(vehicle_class)["curb"])
	if strength > 0.0:
		_strength = strength
		_face_probe = LOW_NOSE_PROBE
		_face_limit = LOW_NOSE_FACE
		_ground_reach = LOW_NOSE_GROUND
		_min_speed = LOW_NOSE_SPEED


func reset() -> void:
	_active_time = 0.0


func step(vehicle: VehicleBody3D, wheels: Array[VehicleWheel3D], delta: float) -> void:
	if vehicle == null or wheels.size() < 4:
		return
	var forward := -vehicle.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		return
	forward = forward.normalized()
	var speed := vehicle.linear_velocity.dot(forward)
	if vehicle.engine_force >= -1.0 or speed < _min_speed or speed > MAX_SPEED:
		_fade(delta)
		return
	if _excluded != vehicle.get_rid():
		_excluded = vehicle.get_rid()
		_query.exclude = [_excluded]
	var ground := _cast(vehicle, vehicle.global_position + Vector3.UP * 0.8,
		vehicle.global_position - Vector3.UP * _ground_reach)
	if ground.is_empty() or not (ground["collider"] is StaticBody3D):
		_fade(delta)
		return
	var ground_y: float = (ground["position"] as Vector3).y
	var curb_y := _curb_ahead(vehicle, wheels, forward, ground_y)
	if curb_y <= ground_y or _active_time > MAX_ASSIST_TIME:
		_fade(delta)
		return
	_apply_assist(vehicle, wheels, forward, curb_y - ground_y)
	_active_time += delta


func _fade(delta: float) -> void:
	_active_time = maxf(_active_time - ASSIST_FADE * delta, 0.0)


func _curb_ahead(vehicle: VehicleBody3D, wheels: Array[VehicleWheel3D],
		forward: Vector3, ground_y: float) -> float:
	var best := ground_y
	for wheel in wheels:
		if not wheel.use_as_steering:
			continue
		var wx := wheel.global_position.x
		var wz := wheel.global_position.z
		var under := _cast(vehicle, Vector3(wx, ground_y + 0.6, wz),
			Vector3(wx, ground_y - 0.1, wz))
		if not under.is_empty() \
				and (under["position"] as Vector3).y > ground_y + MIN_STEP_HEIGHT:
			continue
		var origin := Vector3(wx, ground_y + LOW_PROBE, wz)
		var face := _cast(vehicle, origin, origin + forward * _face_probe)
		var top_y := _face_top(vehicle, face, forward, ground_y)
		if top_y > best:
			best = top_y
	return best


func _face_top(vehicle: VehicleBody3D, face: Dictionary, forward: Vector3,
		ground_y: float) -> float:
	if face.is_empty() or not (face["collider"] is StaticBody3D):
		return ground_y
	var normal: Vector3 = face["normal"]
	if normal.dot(forward) > _face_limit:
		return ground_y
	var hit: Vector3 = face["position"]
	var ahead := hit + forward * TOP_AHEAD
	var top := _cast(vehicle, Vector3(ahead.x, ground_y + 0.8, ahead.z),
		Vector3(ahead.x, ground_y - 0.1, ahead.z))
	if top.is_empty() or not (top["collider"] is StaticBody3D):
		return ground_y
	var height := (top["position"] as Vector3).y - ground_y
	if height < MIN_STEP_HEIGHT or height > MAX_STEP_HEIGHT + 0.005:
		return ground_y
	return (top["position"] as Vector3).y


func _apply_assist(vehicle: VehicleBody3D, wheels: Array[VehicleWheel3D],
		forward: Vector3, step_height: float) -> void:
	var front := _front_point(vehicle, wheels)
	var offset := front - vehicle.global_position
	var ratio := clampf(step_height / MAX_STEP_HEIGHT, 0.3, 1.0) * _strength
	if vehicle.linear_velocity.y < MAX_LIFT_SPEED:
		var lift := Vector3.UP * vehicle.mass * LIFT_ACCEL * ratio
		vehicle.apply_force(lift, offset)
	var forward_speed := vehicle.linear_velocity.dot(forward)
	if forward_speed < MAX_SPEED * 0.55:
		vehicle.apply_central_force(forward * vehicle.mass * PUSH_ACCEL * ratio)


func _front_point(vehicle: VehicleBody3D, wheels: Array[VehicleWheel3D]) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for wheel in wheels:
		if wheel.use_as_steering:
			sum += wheel.global_position
			count += 1
	if count == 0:
		return vehicle.global_position
	return sum / float(count)


func _cast(vehicle: VehicleBody3D, from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return vehicle.get_world_3d().direct_space_state.intersect_ray(_query)
