extends RefCounted
## Escalones bajos (banquetas de 0,18 m, bordes y umbrales): al chocar, mide
## el borde y sube el cuerpo con suavizado exponencial hasta quedar por encima.

const STEP_HEIGHT := 0.28
const STEP_PROBE := 0.5
const STEP_SMOOTH := 18.0
const STEP_FEET := 0.9

var _subiendo := false
var _escalon_y := 0.0


func reset() -> void:
	_subiendo = false


func step(body: CharacterBody3D, delta: float, dir: Vector3, swimming: bool, dead: bool) -> void:
	if swimming or dead or body.velocity.y > 0.5 or dir.length_squared() < 0.25 \
			or (not body.is_on_floor() and not _subiendo):
		_subiendo = false
		return
	if not _subiendo or absf(_escalon_y - body.global_position.y) > STEP_HEIGHT + 0.02:
		var subida := _altura_escalon(body, dir)
		_subiendo = subida > 0.0
		if not _subiendo:
			return
		_escalon_y = body.global_position.y + subida + 0.02
	body.global_position.y = lerpf(
		body.global_position.y, _escalon_y, 1.0 - exp(-STEP_SMOOTH * delta))
	body.velocity.y = maxf(body.velocity.y, 0.01)
	if body.global_position.y < _escalon_y - 0.02:
		return
	var pie := body.global_position + Vector3.UP * (0.05 - STEP_FEET)
	var espacio := body.get_world_3d().direct_space_state
	if _rayo(body, espacio, pie, pie - Vector3.UP * 0.2).is_empty():
		return
	_subiendo = false


func _altura_escalon(body: CharacterBody3D, dir: Vector3) -> float:
	if not body.is_on_wall():
		return 0.0
	var pies := body.global_position + Vector3.UP * (0.04 - STEP_FEET)
	var espacio := body.get_world_3d().direct_space_state
	var borde := _rayo(body, espacio, pies, pies + dir * STEP_PROBE)
	if borde.is_empty() or not (borde["collider"] is StaticBody3D):
		return 0.0
	var alto := pies + Vector3.UP * (STEP_HEIGHT + 0.02)
	if not _rayo(body, espacio, alto, alto + dir * STEP_PROBE).is_empty():
		return 0.0
	var sonda: Vector3 = (borde["position"] as Vector3) + dir * 0.12
	var suelo := _rayo(body, espacio,
		sonda + Vector3.UP * (STEP_HEIGHT + 0.02), sonda - Vector3.UP * 0.06)
	if suelo.is_empty() or not (suelo["collider"] is StaticBody3D):
		return 0.0
	var subida := float((suelo["position"] as Vector3).y) - body.global_position.y + STEP_FEET
	return subida if subida >= 0.02 and subida <= STEP_HEIGHT else 0.0


func _rayo(body: CharacterBody3D, espacio: PhysicsDirectSpaceState3D,
		a: Vector3, b: Vector3) -> Dictionary:
	return espacio.intersect_ray(
		PhysicsRayQueryParameters3D.create(a, b, body.collision_mask, [body.get_rid()]))
