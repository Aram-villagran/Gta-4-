extends Node
## Rebanada 10: el humanoide de cajas se sustituye por el modelo Quaternius
## rigueado (scripts/visual/character_rig_visual.gd). Comprueba el contrato
## del rig, el BlendSpace1D, la locomoción, la escala, el tinte por rol y el
## frente del modelo. Se ejecuta desde tools/slice2_smoke.gd al final.

## Carga diferida: un preload aquí obligaría a compilar los scripts de las
## escenas antes de que existan los autoloads del proyecto.
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const POLICE_SCENE := "res://scenes/police/police_officer.tscn"
const EXPECTED_BONES := 65
const MIN_HEIGHT := 1.6
const MAX_HEIGHT := 2.0
const FOOT_TOLERANCE := 0.1
const SPEED := 4.0
const SPEED_MS := 500
const REST_MS := 1400
const MOVE_GAIN := 0.2
const REST_TOLERANCE := 0.3
const REQUIRED_CLIPS := ["Idle", "Walk", "Sprint"]

var _tree: SceneTree = null
var _check: Callable = Callable()
var _player: Node3D = null
var _spawned: Array[Node] = []
var _started := false
var _done := false


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_player = tree.get_first_node_in_group("player") as Node3D


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	var ped := _spawn(PED_SCENE)
	var cop := _spawn(POLICE_SCENE)
	await _tree.process_frame
	await _tree.process_frame
	# El AnimationTree crea sus parámetros al arrancar la máquina de estados.
	await _wait_ms(300)
	var player_visual := _visual_of(_player)
	var civil_visual := _visual_of(ped)
	var cop_visual := _visual_of(cop)
	_check_scenes(player_visual, civil_visual, cop_visual)
	_check_blend_space(player_visual)
	await _check_locomotion(player_visual)
	_check_scale(civil_visual)
	_check_tint(civil_visual, cop_visual)
	_check_forward(civil_visual)
	for node in _spawned:
		if is_instance_valid(node):
			node.queue_free()
	_done = true


## Instancia una escena lejos del jugador y con la física apagada: solo se
## usa para leer el Visual, sin alterar la simulación de las demás rebanadas.
func _spawn(scene_path: String) -> Node:
	var scene := load(scene_path) as PackedScene
	if scene == null:
		return null
	var node: Node = scene.instantiate()
	_spawned.append(node)
	_tree.root.add_child(node)
	if node is Node3D:
		(node as Node3D).position = Vector3(800.0 + 8.0 * _spawned.size(), 0.0, 800.0)
	node.set_physics_process(false)
	if node.get("_active") != null:
		node.set("_active", false)
	return node


func _visual_of(body: Node) -> Node3D:
	if body == null or not is_instance_valid(body):
		return null
	return body.get_node_or_null("Visual") as Node3D


func _has_rig(visual: Node) -> bool:
	return visual != null and is_instance_valid(visual) \
		and visual.has_method("has_rig") and bool(visual.has_rig())


func _check_scenes(player_visual: Node3D, civil_visual: Node3D,
		cop_visual: Node3D) -> void:
	print("[70] Jugador, peatón y policía montan el rig Quaternius")
	var cases := [["jugador", player_visual], ["peatón", civil_visual],
		["policía", cop_visual]]
	for entry in cases:
		var label: String = entry[0]
		var visual = entry[1]
		if visual == null or not visual.has_method("has_rig"):
			_check.call(false, "%s: el Visual monta character_rig_visual.gd" % label)
			continue
		var rigged: bool = bool(visual.has_rig())
		var bones: int = -1
		if visual.has_method("rig_bone_count"):
			bones = int(visual.rig_bone_count())
		_check.call(rigged and bones == EXPECTED_BONES,
			"%s: has_rig()=%s y %d huesos (esperado %d)"
				% [label, rigged, bones, EXPECTED_BONES])


func _check_blend_space(visual: Node3D) -> void:
	print("[71] AnimationTree con BlendSpace1D y clips Idle, Walk y Sprint")
	if not _has_rig(visual):
		_check.call(false, "hay un Visual con rig para leer el AnimationTree")
		return
	var tree_node := _find_animation_tree(visual.get_parent())
	_check.call(tree_node != null, "el rig expone un nodo AnimationTree")
	var clips: Array = []
	if visual.has_method("clip_names"):
		clips = visual.clip_names()
	var missing: Array[String] = []
	for clip in REQUIRED_CLIPS:
		if not clips.has(clip):
			missing.append(clip)
	_check.call(missing.is_empty(),
		"clip_names() incluye Idle, Walk y Sprint (%d clips)" % clips.size())
	if tree_node == null:
		return
	_check.call(_blend_space_of(tree_node) != null,
		"el AnimationTree contiene un AnimationNodeBlendSpace1D")
	var blend: Variant = null
	if visual.has_method("blend_position"):
		blend = visual.blend_position()
	var blend_ok: bool = typeof(blend) in [TYPE_FLOAT, TYPE_INT] \
		and float(blend) >= -1.0 and float(blend) <= 2.0
	_check.call(blend_ok, "blend_position() = %s, entre -1 y 2" % str(blend))


func _find_animation_tree(node: Node) -> AnimationTree:
	if node == null:
		return null
	if node is AnimationTree:
		return node as AnimationTree
	for child in node.get_children():
		var found := _find_animation_tree(child)
		if found != null:
			return found
	return null


func _blend_space_of(tree_node: AnimationTree) -> AnimationNodeBlendSpace1D:
	var root: AnimationNode = tree_node.tree_root
	if root is AnimationNodeBlendSpace1D:
		return root as AnimationNodeBlendSpace1D
	if root is AnimationNodeStateMachine:
		var machine := root as AnimationNodeStateMachine
		for state_name in machine.get_node_list():
			var child: AnimationNode = machine.get_node(state_name)
			if child is AnimationNodeBlendSpace1D:
				return child as AnimationNodeBlendSpace1D
	return null


func _check_locomotion(visual: Node3D) -> void:
	print("[72] El jugador anima al moverse y vuelve al reposo")
	if not _has_rig(visual) or _player == null or not visual.has_method("blend_position"):
		_check.call(false, "hay jugador con rig y blend_position() para medir")
		return
	var start: float = float(visual.blend_position())
	var was_active := true
	if _player.get("active") is bool:
		was_active = bool(_player.get("active"))
	_player.set("active", false)
	_player.velocity = Vector3(SPEED, 0.0, 0.0)
	await _wait_ms(SPEED_MS)
	var peak: float = maxf(start, float(visual.blend_position()))
	_player.velocity = Vector3.ZERO
	_check.call(peak >= start + MOVE_GAIN,
		"blend_position() sube de %.2f a %.2f a %.1f m/s"
			% [start, peak, SPEED])
	await _wait_ms(REST_MS)
	var rest: float = float(visual.blend_position())
	_check.call(rest <= start + REST_TOLERANCE,
		"al parar vuelve a %.2f (inicio %.2f)" % [rest, start])
	_player.velocity = Vector3.ZERO
	_player.set("active", was_active)


func _wait_ms(ms: int) -> void:
	var deadline := Time.get_ticks_msec() + ms
	var guard := 0
	while Time.get_ticks_msec() < deadline and guard < 5000:
		guard += 1
		await _tree.process_frame


func _check_scale(visual: Node3D) -> void:
	print("[73] El visual mide unos 1,8 m con los pies en el origen")
	if visual == null:
		_check.call(false, "hay Visual del peatón para medir su caja")
		return
	var data := _aabb_relative(visual)
	if not bool(data[0]):
		_check.call(false, "el modelo tiene mallas para calcular su AABB")
		return
	var box: AABB = data[1]
	_check.call(box.size.y >= MIN_HEIGHT and box.size.y <= MAX_HEIGHT,
		"alto del modelo %.2f m (entre %.1f y %.1f)"
			% [box.size.y, MIN_HEIGHT, MAX_HEIGHT])
	_check.call(absf(box.position.y + 0.9) < FOOT_TOLERANCE,
		"los pies quedan %.3f m bajo el origen del Visual" % -box.position.y)


## AABB de todas las mallas del Visual expresado en su espacio local.
func _aabb_relative(visual: Node3D) -> Array:
	var acc := {"has": false, "box": AABB()}
	_accumulate(visual, visual.global_transform.affine_inverse(), acc)
	return [acc["has"], acc["box"]]


func _accumulate(node: Node, inv: Transform3D, acc: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			var box: AABB = (inv * mesh_node.global_transform) * mesh_node.get_aabb()
			if bool(acc["has"]):
				acc["box"] = (acc["box"] as AABB).merge(box)
			else:
				acc["box"] = box
				acc["has"] = true
	for child in node.get_children():
		_accumulate(child, inv, acc)


func _check_tint(civil_visual: Node3D, cop_visual: Node3D) -> void:
	print("[74] get_body_material() cambia de tinte por rol")
	var civil := _material_of(civil_visual)
	var cop := _material_of(cop_visual)
	_check.call(civil != null and cop != null,
		"peatón y policía devuelven un Material no nulo")
	if civil == null or cop == null:
		return
	var different: bool = civil != cop
	if civil is StandardMaterial3D and cop is StandardMaterial3D:
		different = different or (civil as StandardMaterial3D).albedo_color \
			!= (cop as StandardMaterial3D).albedo_color
	_check.call(different, "el material del policía difiere del civil")


func _material_of(visual: Node3D) -> Material:
	if visual == null or not visual.has_method("get_body_material"):
		return null
	var mat: Variant = visual.get_body_material()
	return mat as Material


func _check_forward(visual: Node3D) -> void:
	print("[75] El frente del modelo apunta a -Z")
	if visual == null:
		_check.call(false, "hay Visual del peatón para comprobar el frente")
		return
	var model := _find_model(visual)
	if model == null:
		_check.call(false, "el Visual contiene un nodo Model")
		return
	var visual_z := visual.global_transform.basis.z.normalized()
	var model_z := model.global_transform.basis.z.normalized()
	var dot := visual_z.dot(model_z)
	_check.call(dot < 0.0 and absf(dot) > 0.9,
		"Visual y Model miran en sentidos opuestos (dot %.2f)" % dot)


func _find_model(node: Node) -> Node3D:
	for child in node.get_children():
		if child is Node3D and child.name == "Model":
			return child as Node3D
		var found := _find_model(child)
		if found != null:
			return found
	return null
