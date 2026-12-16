extends Node
## Escudo humano: con G a pie se agarra al peatón más cercano y se usa como
## cobertura; el daño recibido lo absorbe él. Se suelta con G o al morir.

const RANGE := 4.0
const HOLD_OFFSET := Vector3(0.0, 0.95, -0.95)
const PED_LAYERS := Vector2i(4, 1)  # capa y máscara de un peatón, por si falta el meta

var _player: Node3D = null
var _held = null


func _ready() -> void:
	_player = get_parent() as Node3D


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.physical_keycode != KEY_G:
		return
	if _player == null or not _player.active or _player.is_dead():
		return
	toggle()


func _process(_delta: float) -> void:
	if _held == null:
		return
	if not is_instance_valid(_held):
		_player.clear_shield()
		_held = null
	elif _held.get_state() == "dead":
		release(false)  # suelta el cuerpo en vez de dejarlo colgado del jugador
	elif not _player.active:
		release(false)


func toggle() -> void:
	if _held != null:
		release(true)
	else:
		grab()


func grab() -> bool:
	if _held != null or _player == null:
		return false
	var best = null
	var best_distance := RANGE
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if ped == _player or ped.get_state() == "dead":
			continue
		var distance: float = _player.global_position.distance_to(ped.global_position)
		if distance < best_distance:
			best_distance = distance
			best = ped
	if best == null:
		return false
	_held = best
	best.set_physics_process(false)
	best.set_meta(&"shield_layers", Vector2i(best.collision_layer, best.collision_mask))
	best.collision_layer = 0
	best.collision_mask = 0
	best.reparent(_player, false)
	best.position = HOLD_OFFSET
	best.rotation = Vector3.ZERO
	_player.set_shield(best)
	return true


func release(flee: bool) -> void:
	var ped = _held
	_held = null
	if _player != null:
		_player.clear_shield()
	if ped == null or not is_instance_valid(ped):
		return
	var drop_position: Vector3 = _player.global_position \
		+ (-_player.global_transform.basis.z) * 1.2 + Vector3.UP * 0.1
	var world := get_tree().current_scene
	if world == null:
		world = _player.get_parent()
	# Si murió ya se soltó solo: reparentar al mismo padre con keep=false
	# devolvería el cuerpo al origen.
	if ped.get_parent() != world:
		ped.reparent(world, false)
	ped.global_position = drop_position
	if ped.get_state() != "dead":
		var layers: Vector2i = ped.get_meta(&"shield_layers", PED_LAYERS)
		ped.collision_layer = layers.x
		ped.collision_mask = layers.y
		ped.set_physics_process(true)
		if flee and ped.has_method("trigger_panic"):
			ped.trigger_panic()


func is_holding() -> bool:
	return _held != null and is_instance_valid(_held)


func held_ped():
	return _held
