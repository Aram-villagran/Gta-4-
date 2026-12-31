extends RefCounted
## Construye un ragdoll físico (PhysicalBoneSimulator3D) sobre el esqueleto
## Quaternius, lo coloca en el lugar del cuerpo abatido y lo elimina solo.

const MALE_MODEL := "res://assets/quaternius/universal_base_characters/Superhero_Male_FullBody.gltf"
const FEMALE_MODEL := "res://assets/quaternius/universal_base_characters/Superhero_Female_FullBody.gltf"
const Rig := preload("res://scripts/visual/character_rig_visual.gd")
const RagdollRest := preload("res://scripts/pedestrian/ragdoll_rest.gd")
## Capa propia de los huesos (10): chocan con el mundo y los coches, pero no
## entre sí (cápsulas solapadas en cadera y hombros = espasmos) ni con balas.
const BONE_LAYER := 1 << 9
const BONE_MASK := 1 | 2
## Tope del impulso de muerte: explosiones y atropellos no lanzan el cuerpo a
## velocidades que las articulaciones no pueden seguir.
const MAX_IMPULSE := 20.0
const BASE_LINEAR_DAMP := 0.3
const BASE_ANGULAR_DAMP := 1.5
const TARGET_HEIGHT := 1.8
const HALF_HEIGHT := TARGET_HEIGHT * 0.5
## [hueso, hijo que marca su extremo, articulación, masa, radio de cápsula]
## Amortiguación de un solo uso para el próximo ragdoll (muertes a puñetazos):
## quien la fija la devuelve a 0 tras el golpe, _launch también la consume.
static var damp_next := 0.0

const BONES := [
	["pelvis", "spine_01", "none", 14.0, 0.13],
	["spine_01", "spine_02", "cone", 10.0, 0.115],
	["spine_02", "spine_03", "cone", 12.0, 0.135],
	["Head", "", "cone", 5.0, 0.1],
	["upperarm_l", "lowerarm_l", "pin", 3.0, 0.05],
	["lowerarm_l", "hand_l", "pin", 2.0, 0.042],
	["upperarm_r", "lowerarm_r", "pin", 3.0, 0.05],
	["lowerarm_r", "hand_r", "pin", 2.0, 0.042],
	["thigh_l", "calf_l", "pin", 7.0, 0.085],
	["calf_l", "foot_l", "pin", 4.0, 0.065],
	["thigh_r", "calf_r", "pin", 7.0, 0.085],
	["calf_r", "foot_r", "pin", 4.0, 0.065],
]


static func spawn(parent: Node, transform3d: Transform3D, material: Material,
		impulse: Vector3, lifetime: float = 10.0, female: int = -1, body := Vector2.ONE) -> Node3D:
	if parent == null:
		return null

	var ragdoll := Node3D.new()
	ragdoll.name = "Ragdoll"
	parent.add_child(ragdoll)
	ragdoll.global_transform = transform3d

	var model := _load_model(transform3d.origin, female)
	ragdoll.add_child(model)
	_fit_model(model, body.x)
	_apply_tint(model, material)
	_pose_idle(ragdoll, model)

	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		ragdoll.queue_free()
		return null
	var bones := _build_rig(skeleton, body.y)
	_ignore_player(bones, parent.get_tree())
	_launch(bones, impulse)
	var rest := RagdollRest.new()
	rest.name = "RagdollRest"
	rest.bones = bones
	ragdoll.add_child(rest)

	var timer := Timer.new()
	timer.wait_time = lifetime
	timer.one_shot = true
	timer.timeout.connect(ragdoll.queue_free)
	ragdoll.add_child(timer)
	timer.start()
	return ragdoll


## Por defecto imita al cuerpo original (hash de la posición), 0/1 lo fijan.
static func _load_model(origin: Vector3, female: int) -> Node3D:
	var es_mujer := posmod(str(origin.round()).hash(), 100) < 40 if female < 0 else female > 0
	var path := FEMALE_MODEL if es_mujer else MALE_MODEL
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = PI
	return model


## Escala el modelo a 1,8 m y lo baja media cápsula para que los pies toquen
## el suelo con el origen del ragdoll en el centro del cuerpo.
static func _fit_model(model: Node3D, height := 1.0) -> void:
	var inverse := model.global_transform.affine_inverse()
	var box := AABB()
	var found := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var local: AABB = (inverse * mesh_node.global_transform) * mesh_node.get_aabb()
		box = local if not found else box.merge(local)
		found = true
	if not found:
		return
	# Escala uniforme (física estable): la altura del NPC, los pies, en la base.
	var factor := TARGET_HEIGHT / maxf(box.size.y, 0.01) * clampf(height, 0.9, 1.1)
	model.scale = Vector3.ONE * factor
	model.position.y = -box.position.y * factor - HALF_HEIGHT


## Arranca la simulación desde una pose de reposo natural en lugar de la T.
static func _pose_idle(ragdoll: Node3D, model: Node3D) -> void:
	var library := Rig._library()
	if library == null or not library.has_animation("Idle"):
		return
	var player := AnimationPlayer.new()
	player.name = "PosePlayer"
	player.root_node = NodePath("../Model")
	ragdoll.add_child(player)
	player.add_animation_library("rig", library)
	player.play("rig/Idle")
	player.advance(0.4)
	player.stop(true)
	# Corte limpio: nada anima el esqueleto una vez que manda la física.
	ragdoll.remove_child(player)
	player.free()
	for mixer in model.find_children("*", "AnimationMixer", true, false):
		(mixer as AnimationMixer).active = false


## Materiales teñidos compartidos entre ragdolls: se conservan vivos para que
## liberar un cuerpo no destruya un material mientras el render lo consulta.
static var _tinted := {}


## Duplica los materiales del modelo y aplica el tinte del cuerpo original.
static func _apply_tint(model: Node3D, material: Material) -> void:
	if not material is StandardMaterial3D or material.has_meta(&"npc_pool"):
		return  # los del pool de NpcAppearance los pone dress_ragdoll
	var tint := (material as StandardMaterial3D).albedo_color
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for surface in mesh_node.mesh.get_surface_count():
			var source := mesh_node.get_active_material(surface)
			if source == null:
				source = mesh_node.mesh.surface_get_material(surface)
			if source == null:
				continue
			var key := "%d:%s" % [source.get_instance_id(), tint.to_html()]
			var copy: Material = _tinted.get(key)
			if copy == null:
				copy = source.duplicate() as Material
				if copy is StandardMaterial3D:
					(copy as StandardMaterial3D).albedo_color *= tint
				_tinted[key] = copy
			mesh_node.set_surface_override_material(surface, copy)


static func _build_rig(skeleton: Skeleton3D, build := 1.0) -> Array[PhysicalBone3D]:
	var simulator := PhysicalBoneSimulator3D.new()
	simulator.name = "PhysicalBoneSimulator3D"
	skeleton.add_child(simulator)
	var bones: Array[PhysicalBone3D] = []
	for spec in BONES:
		var bone := _make_bone(skeleton, spec, build)
		if bone != null:
			simulator.add_child(bone)
			bones.append(bone)
	simulator.physical_bones_start_simulation()
	return bones


static func _make_bone(skeleton: Skeleton3D, spec: Array, build := 1.0) -> PhysicalBone3D:
	var index := skeleton.find_bone(spec[0])
	if index < 0:
		return null
	var rest := skeleton.get_bone_global_rest(index)
	var start := rest.origin
	var end := start
	if spec[1] != "":
		var child := skeleton.find_bone(spec[1])
		if child >= 0:
			end = skeleton.get_bone_global_rest(child).origin
	if start.distance_to(end) < 0.02:
		end = start + Vector3(0.0, 0.2, 0.0)
	var length := maxf(start.distance_to(end), 0.08)
	# Complexión: torso y brazos más gruesos y pesados, las piernas no engordan
	# para no hundir los tobillos en el suelo al nacer el cuerpo.
	var girth := 1.0 if String(spec[0]).begins_with("thigh") or String(spec[0]).begins_with("calf") else clampf(build, 0.85, 1.15)
	var radius: float = spec[4] * girth
	# Eje Y de la cápsula alineado con la dirección del hueso en su espacio.
	var direction := (rest.basis.inverse() * (end - start)).normalized()
	var bone := PhysicalBone3D.new()
	bone.name = "PhysicalBone_" + spec[0]
	bone.bone_name = spec[0]
	bone.mass = spec[3] * clampf(build, 0.85, 1.15)
	bone.joint_type = _joint_type(spec[2])
	bone.collision_layer = BONE_LAYER
	bone.collision_mask = BONE_MASK
	bone.add_child(_bone_shape(direction, length, radius))
	return bone


static func _bone_shape(direction: Vector3, length: float, radius: float) -> CollisionShape3D:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(length + radius * 2.0, radius * 2.0 + 0.01)
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.quaternion = Quaternion(Vector3.UP, direction)
	collision.position = direction * (length * 0.5)
	return collision


static func _joint_type(name: String) -> PhysicalBone3D.JointType:
	if name == "cone":
		return PhysicalBone3D.JOINT_TYPE_CONE
	if name == "pin":
		return PhysicalBone3D.JOINT_TYPE_PIN
	return PhysicalBone3D.JOINT_TYPE_NONE


static func capped_impulse(impulse: Vector3) -> Vector3:
	return impulse.limit_length(MAX_IMPULSE)


## El jugador vivo (y su cápsula) no empuja ni es empujado por los cuerpos.
static func _ignore_player(bones: Array[PhysicalBone3D], tree: SceneTree) -> void:
	var player := tree.get_first_node_in_group("player") as PhysicsBody3D
	if player == null:
		return
	for bone in bones:
		bone.add_collision_exception_with(player)


## Lanza todo el cuerpo con la velocidad del impacto (con tope) y un empujón
## extra al pecho. Un solo giro para todos los huesos: giros distintos por
## hueso hacían pelear a las articulaciones desde el primer tick.
static func _launch(bones: Array[PhysicalBone3D], impulse: Vector3) -> void:
	impulse = capped_impulse(impulse)
	var push := impulse * 0.5
	var spin := Vector3(randf_range(-1.5, 1.5), randf_range(-1.0, 1.0), randf_range(-1.5, 1.5))
	var trunk: PhysicalBone3D = null
	for bone in bones:
		bone.linear_velocity = push
		bone.angular_velocity = spin
		bone.linear_damp = maxf(damp_next, BASE_LINEAR_DAMP)
		bone.angular_damp = maxf(damp_next * 2.0, BASE_ANGULAR_DAMP)
		if bone.bone_name == "spine_02":
			trunk = bone
	damp_next = 0.0
	if trunk != null:
		trunk.apply_central_impulse(impulse * 4.0)
