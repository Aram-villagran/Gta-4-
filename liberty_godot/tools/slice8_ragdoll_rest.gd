extends RefCounted
## Rebanada 8, pasos [41e]: muerte limpia. Lanza un ragdoll de NPC y el ragdoll
## de muerte del jugador (_spawn_death_ragdoll) con impulsos desmesurados y
## comprueba el corte de pose, la capa propia de los huesos, el tope de
## impulso, que no estallan y que acaban dormidos y quietos en el suelo.
## Slice8Checks encadena los pasos.

const SPAWNER := "res://scripts/pedestrian/ragdoll_spawner.gd"
const HUGE := Vector3(400.0, 300.0, -500.0)

const WAIT_REST := 20.0
var _waited := 0.0
var _frozen: Array[Node] = []
## Calma física real de los huesos durante la espera, además del reposo dormido.
var _settle_guard: RagdollSettleGuard = RagdollSettleGuard.new(WAIT_REST, 4)
var _tree: SceneTree = null
var _player = null
var _check: Callable = Callable()
var _spawner = null
var _npc: Node3D = null
var _own: Node3D = null
var _anchor := {}


func setup(tree: SceneTree, player, check_cb: Callable) -> void:
	_tree = tree
	_player = player
	_check = check_cb


func spawn_step() -> void:
	print("[41e] Muerte limpia: ragdoll de NPC y del jugador sin espasmos")
	_spawner = load(SPAWNER)
	if _player == null or _spawner == null:
		_check.call(false, "hay jugador y generador de ragdolls")
		return
	_freeze_traffic(true)
	_check.call(_spawner.capped_impulse(HUGE).length() <= _spawner.MAX_IMPULSE + 0.001,
		"el impulso de muerte tiene tope (%.0f → %.0f)" % [HUGE.length(), _spawner.capped_impulse(HUGE).length()])
	var side: Vector3 = _player.global_transform.basis.x
	side = Vector3(side.x, 0.0, side.z).normalized()
	_npc = _spawner.spawn(_tree.root, Transform3D(Basis(), _player.global_position + side * 4.0 + Vector3.UP * 0.9),
		null, HUGE, 30.0, 0)
	_player.call("_spawn_death_ragdoll", HUGE)
	_own = _player.get("_ragdoll")
	for pair in [[_npc, "NPC"], [_own, "jugador"]]:
		_transition(pair[0], pair[1])


func _transition(body: Node3D, who: String) -> void:
	if body == null:
		_check.call(false, "aparece el ragdoll del %s" % who)
		return
	var animating := 0
	for mixer in body.find_children("*", "AnimationMixer", true, false):
		if (mixer as AnimationMixer).active:
			animating += 1
	_check.call(animating == 0, "corte limpio de pose en el ragdoll del %s (%d animadores)" % [who, animating])
	var bones := _bones(body)
	var layered := not bones.is_empty()
	for bone in bones:
		layered = layered and bone.collision_layer == _spawner.BONE_LAYER \
			and (bone.collision_mask & _spawner.BONE_LAYER) == 0 \
			and bone.get_collision_exceptions().has(_player)
	_check.call(layered, "los huesos del %s no chocan entre sí ni con la cápsula del jugador (%d)" % [who, bones.size()])
	var rest = body.get_node_or_null("RagdollRest")
	_check.call(rest != null and not rest.settled, "el ragdoll del %s cae antes de dormirse" % who)


func motion_step() -> void:
	for pair in [[_npc, "NPC"], [_own, "jugador"]]:
		if pair[0] != null:
			var top := _max_speed(pair[0])
			_check.call(top < 25.0, "el ragdoll del %s no sale disparado (%.1f m/s)" % [pair[1], top])


## Espera a que ambos ragdolls estén asentados y dormidos, hasta WAIT_REST
## segundos: dormirse depende del motor y medirlo a tiempo fijo era intermitente.
## La espera solo termina cuando la guardia confirma calma física estable en
## los huesos y RagdollRest también declara el reposo dormido.
func wait_rest_step() -> Variant:
	_waited += 0.1
	_freeze_traffic(true)  # también los que la ciudad genera durante la espera: un roce despierta los huesos
	if _waited >= WAIT_REST:
		return null
	var bones: Array = []
	for body in [_npc, _own]:
		if body != null and is_instance_valid(body):
			bones.append_array(_bones(body))
	_settle_guard.step_bodies(0.1, bones)
	if not _settle_guard.is_settled():
		return &"retry"
	for body in [_npc, _own]:
		if body == null or not is_instance_valid(body): continue
		var rest = body.get_node_or_null("RagdollRest")
		if rest == null or not rest.settled or not _asleep(body): return &"retry"
	return null


func settle_step() -> void:
	for pair in [[_npc, "NPC"], [_own, "jugador"]]:
		if not is_instance_valid(pair[0]): continue  # ya liberado: asignarlo a Node3D lanza error
		var body: Node3D = pair[0]
		if body == null or not is_instance_valid(body):
			continue
		var rest = body.get_node_or_null("RagdollRest")
		_check.call(rest != null and rest.settled and _asleep(body),
			"el ragdoll del %s reposa dormido en el suelo (%s, %.1f s, giro %.2f rad/s)" % [pair[1],
				rest != null and rest.settled, rest._age if rest != null else -1.0, _max_spin(body)])
		_anchor[pair[1]] = _snapshot(body)


func still_step() -> void:
	for pair in [[_npc, "NPC"], [_own, "jugador"]]:
		if not is_instance_valid(pair[0]): continue  # ya liberado: asignarlo a Node3D lanza error
		var body: Node3D = pair[0]
		if body == null or not is_instance_valid(body) or not _anchor.has(pair[1]):
			continue
		var drift := 0.0
		var before: Array = _anchor[pair[1]]
		var bones := _bones(body)
		for i in mini(before.size(), bones.size()):
			drift = maxf(drift, bones[i].global_position.distance_to(before[i]))
		_check.call(drift < 0.01 and _asleep(body) and _max_speed(body) < 0.05,
			"el ragdoll del %s ya no vibra (%.4f m)" % [pair[1], drift])
	_freeze_traffic(false)
	if _npc != null and is_instance_valid(_npc):
		_npc.queue_free()
	_player.call("_clear_ragdoll")
	var rig = _tree.get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target"):
		rig.set_target(_player, false)
	_npc = null
	_own = null


## Detiene tráfico y peatones de la ciudad durante la ventana de reposo:
## un roce ajeno reinicia la calma de los huesos y alarga la espera.
func _freeze_traffic(freeze: bool) -> void:
	if not freeze:
		for node in _frozen:
			if is_instance_valid(node):
				node.process_mode = Node.PROCESS_MODE_INHERIT
				if node.has_meta(&"loco_layer"): node.collision_layer = int(node.get_meta(&"loco_layer"))
		_frozen.clear()
		return
	for node in _tree.get_nodes_in_group(&"vehicles") + _tree.get_nodes_in_group(&"pedestrians"):
		if node.process_mode != Node.PROCESS_MODE_DISABLED:
			node.process_mode = Node.PROCESS_MODE_DISABLED
			if node is CollisionObject3D:
				node.set_meta(&"loco_layer", node.collision_layer)
				node.collision_layer = 0
			_frozen.append(node)


func _bones(body: Node) -> Array[PhysicalBone3D]:
	var out: Array[PhysicalBone3D] = []
	for node in body.find_children("PhysicalBone_*", "PhysicalBone3D", true, false):
		out.append(node as PhysicalBone3D)
	return out


func _max_speed(body: Node) -> float:
	var top := 0.0
	for bone in _bones(body):
		top = maxf(top, bone.linear_velocity.length())
	return top


func _asleep(body: Node) -> bool:
	var bones := _bones(body)
	for bone in bones:
		if not PhysicsServer3D.body_get_state(bone.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
			return false
	return not bones.is_empty()


func _snapshot(body: Node) -> Array:
	var out: Array = []
	for bone in _bones(body):
		out.append(bone.global_position)
	return out


func _max_spin(body: Node) -> float:
	var top := 0.0
	for bone in _bones(body):
		top = maxf(top, bone.angular_velocity.length())
	return top
