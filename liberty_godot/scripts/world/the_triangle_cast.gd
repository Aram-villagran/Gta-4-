extends Node3D
## Reparto de The Triangle con el rig humanoide: bailarinas, pista, DJ, guardias y
## clientes. Cada NPC es Model + AnimationPlayer manual con la librería del rig y un
## material por rol cacheado; avanza en tres turnos y dormido ni dibuja ni procesa.

const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")

enum Role { STAGE, PRIVATE, FLOOR, DJ, GUARD, CLIENT, HOSTILE }
enum State { PARTY, FLEE_LANE, FLEE_DOOR, HIDDEN, HOSTILE }

const DANCE := &"rig/Dance"
const TALK := &"rig/Idle_Talking"
const SIT := &"rig/Sitting_Idle"
const IDLE := &"rig/Idle"
const SPRINT := &"rig/Sprint"
const JAB := &"rig/Punch_Jab"
const CROSS := &"rig/Punch_Cross"
const GROUPS := 3
const FLEE_SPEED := 4.6
const GUARD_SPEED := 3.6
const STRIKE_RANGE := 1.5
const STRIKE_DAMAGE := 8.0
const STRIKE_INTERVAL := 1.1
const LANE_Z := 8.0
const DOOR := Vector3(0.0, 0.0, 13.6)
const TINTS: Array[Color] = [
	Color(1.0, 0.55, 0.8), Color(1.0, 0.4, 0.7), Color(0.7, 0.8, 1.0), Color(0.55, 1.0, 0.65),
	Color(0.16, 0.16, 0.19), Color(0.95, 0.85, 0.7), Color(0.65, 0.07, 0.07)]
## [rol, mujer, posición local, orientación, clip]
const SPOTS := [
	[Role.STAGE, true, Vector3(-2.6, 0.375, -11.2), PI, DANCE],
	[Role.STAGE, true, Vector3(0.55, 0.375, -11.0), PI, DANCE],
	[Role.STAGE, true, Vector3(2.6, 0.375, -11.2), PI, DANCE],
	[Role.PRIVATE, true, Vector3(12.0, 0.3, -9.9), PI, DANCE],
	[Role.FLOOR, true, Vector3(-4.0, 0.06, 0.2), 0.6, DANCE],
	[Role.FLOOR, false, Vector3(-1.4, 0.06, 3.6), -2.4, DANCE],
	[Role.FLOOR, true, Vector3(2.1, 0.06, 1.0), 2.9, DANCE],
	[Role.FLOOR, false, Vector3(4.6, 0.06, 4.2), -0.8, DANCE],
	[Role.FLOOR, true, Vector3(-5.6, 0.06, 5.2), 1.9, DANCE],
	[Role.DJ, false, Vector3(-10.4, 0.45, 3.0), -PI * 0.5, DANCE],
	[Role.GUARD, false, Vector3(-1.8, 0.0, 11.0), 0.0, IDLE],
	[Role.GUARD, false, Vector3(1.8, 0.0, 11.0), 0.0, IDLE],
	[Role.CLIENT, false, Vector3(-12.0, 0.0, -9.5), PI, IDLE],
	[Role.CLIENT, false, Vector3(-14.2, 0.0, -6.6), 0.0, TALK],
	[Role.CLIENT, true, Vector3(-11.6, 0.0, -6.6), 0.3, TALK],
	[Role.CLIENT, false, Vector3(-9.4, 0.0, -6.7), -0.4, TALK],
	[Role.CLIENT, true, Vector3(9.6, 0.3, -10.0), PI, SIT],
	[Role.CLIENT, false, Vector3(14.4, 0.3, -10.0), PI, SIT],
]

static var _materials := {}
static var _fits := {}

var _npcs: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _clips: Array[StringName] = []
var _now: Array[StringName] = []
var _roles := PackedInt32Array()
var _states := PackedInt32Array()
var _cooldowns := PackedFloat32Array()
var _group_time := PackedFloat32Array()
var _frame := 0
var _panic := false
var _player: Node3D = null


## Monta el reparto; el escenario y la cabina VIP adoptan a sus bailarinas.
func build(stage: Node, vip: Node) -> void:
	name = "TheTriangleCast"
	_group_time.resize(GROUPS)
	for i in SPOTS.size():
		var spot: Array = SPOTS[i]
		var npc := make_npc(bool(spot[1]), int(spot[0]))
		npc.name = "%s%d" % [Role.keys()[int(spot[0])].capitalize(), i]
		add_child(npc)
		var anim := npc.get_node("Anim") as AnimationPlayer
		anim.speed_scale = 0.88 + 0.06 * float(i % 5)
		_npcs.append(npc)
		_anims.append(anim)
		_clips.append(spot[4])
		_now.append(&"")
		_roles.append(int(spot[0]))
		_states.append(State.PARTY)
		_cooldowns.append(0.0)
		if int(spot[0]) == Role.STAGE and stage != null and stage.has_method("adopt_dancer"):
			stage.adopt_dancer(npc)
		elif int(spot[0]) == Role.PRIVATE and vip != null and vip.has_method("adopt_dancer"):
			vip.adopt_dancer(npc)
	reset_party()


## NPC ligero con el rig: modelo escalado a 1,8 m con los pies en y = 0,
## sin sombras, material de rol compartido y AnimationPlayer manual.
static func make_npc(female: bool, role: int) -> Node3D:
	var npc := Node3D.new()
	var path: String = RigVisual.FEMALE_MODEL if female else RigVisual.MALE_MODEL
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = PI
	npc.add_child(model)
	var fit: Vector2 = _fit(model, path)
	model.scale = Vector3.ONE * fit.x
	model.position.y = fit.y
	var body: MeshInstance3D = null
	var largest := -1.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var size := mesh_node.get_aabb().size
		if mesh_node.mesh != null and size.x * size.y * size.z > largest:
			largest = size.x * size.y * size.z
			body = mesh_node
	npc.set_meta("body", body)
	paint(npc, role)
	var anim := AnimationPlayer.new()
	anim.name = "Anim"
	npc.add_child(anim)
	anim.root_node = NodePath("../Model")
	anim.add_animation_library(&"rig", RigVisual._library())
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return npc


## Escala y altura de pies por modelo, calculadas una sola vez.
static func _fit(model: Node3D, path: String) -> Vector2:
	if _fits.has(path):
		return _fits[path]
	var box := AABB()
	var found := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var xform := Transform3D.IDENTITY
		var walker: Node = mesh_node
		while walker != model and walker is Node3D:
			xform = (walker as Node3D).transform * xform
			walker = walker.get_parent()
		var local: AABB = xform * mesh_node.get_aabb()
		box = local if not found else box.merge(local)
		found = true
	var factor := 1.8 / maxf(box.size.y, 0.01) if found else 1.0
	_fits[path] = Vector2(factor, -box.position.y * factor)
	return _fits[path]


## Material de cuerpo teñido por rol, uno por modelo y rol para todo el club.
static func paint(npc: Node3D, role: int) -> void:
	var body := npc.get_meta("body", null) as MeshInstance3D
	if body == null:
		return
	var source := body.mesh.surface_get_material(0)
	if source == null:
		return
	var key := "%d:%d" % [source.get_instance_id(), role]
	if not _materials.has(key):
		var material := source.duplicate() as Material
		if material is StandardMaterial3D:
			(material as StandardMaterial3D).albedo_color *= TINTS[role]
		_materials[key] = material
	body.set_surface_override_material(0, _materials[key])


func _process(delta: float) -> void:
	if _panic:
		_move(delta)
	for g in GROUPS:
		_group_time[g] += delta
	_frame += 1
	var group := _frame % GROUPS
	var step := _group_time[group]
	_group_time[group] = 0.0
	for i in range(group, _npcs.size(), GROUPS):
		if _npcs[i].visible:
			_anims[i].advance(step)


## Huida por el carril de la pista hasta la puerta y guardias que persiguen.
func _move(delta: float) -> void:
	var target := Vector3.ZERO
	if _player != null and is_instance_valid(_player):
		target = _player.global_position - global_position
	for i in _npcs.size():
		var npc := _npcs[i]
		match _states[i]:
			State.FLEE_LANE, State.FLEE_DOOR:
				var lane := Vector3(clampf(npc.position.x, -3.0, 3.0), 0.0, LANE_Z)
				var goal := lane if _states[i] == State.FLEE_LANE else DOOR
				if _walk(i, goal, FLEE_SPEED, delta) < 0.5:
					if _states[i] == State.FLEE_LANE:
						_states[i] = State.FLEE_DOOR
					else:
						_states[i] = State.HIDDEN
						npc.visible = false
			State.HOSTILE:
				_cooldowns[i] -= delta
				var flat := Vector3(target.x, 0.0, target.z)
				if npc.position.distance_to(flat) > STRIKE_RANGE:
					_walk(i, flat, GUARD_SPEED, delta)
				else:
					_face(npc, flat - npc.position)
					if _cooldowns[i] <= 0.0:
						_cooldowns[i] = STRIKE_INTERVAL
						_play(i, JAB if _frame % 2 == 0 else CROSS)
						_strike(npc)
					elif not _anims[i].is_playing():
						_play(i, IDLE)


func _walk(i: int, goal: Vector3, speed: float, delta: float) -> float:
	var npc := _npcs[i]
	var offset := Vector3(goal.x - npc.position.x, 0.0, goal.z - npc.position.z)
	var distance := offset.length()
	if distance > 0.01:
		npc.position += offset / distance * minf(speed * delta, distance)
		npc.position.y = 0.0
		_face(npc, offset)
	_play(i, SPRINT)
	return distance


func _face(npc: Node3D, direction: Vector3) -> void:
	if absf(direction.x) + absf(direction.z) > 0.001:
		npc.rotation.y = atan2(-direction.x, -direction.z)


func _play(i: int, clip: StringName) -> void:
	if _now[i] == clip:
		return
	_now[i] = clip
	_anims[i].play(clip, 0.15)


func _strike(npc: Node3D) -> void:
	if _player == null or not is_instance_valid(_player) or not _player.has_method("take_damage"):
		return
	var push := _player.global_position - npc.global_position
	push.y = 0.35
	_player.take_damage(STRIKE_DAMAGE, push.normalized() * 5.0, false)


## Corta la fiesta: huyen todos menos los guardias, que van a por el jugador.
func panic(player: Node3D) -> void:
	_player = player
	_panic = true
	for i in _npcs.size():
		if _roles[i] == Role.GUARD:
			_states[i] = State.HOSTILE
			_cooldowns[i] = 0.4
			paint(_npcs[i], Role.HOSTILE)
		elif _npcs[i].visible:
			_states[i] = State.FLEE_LANE
		else:
			_states[i] = State.HIDDEN


## Vuelve a montar la fiesta: posiciones, poses y materiales de origen.
func reset_party() -> void:
	_panic = false
	for i in _npcs.size():
		var spot: Array = SPOTS[i]
		var npc := _npcs[i]
		npc.position = spot[2]
		npc.rotation = Vector3(0.0, float(spot[3]), 0.0)
		npc.visible = _roles[i] != Role.PRIVATE
		_states[i] = State.PARTY
		paint(npc, _roles[i])
		_now[i] = &""
		_play(i, _clips[i])
		_anims[i].seek(fmod(float(i) * 0.37, 0.9), true)


func set_awake(awake: bool) -> void:
	visible = awake
	set_process(awake)


func is_partying() -> bool:
	return not _panic


func npc_count() -> int:
	return _npcs.size()


func role_count(role: int) -> int:
	return _roles.count(role)


func fleeing_count() -> int:
	return _states.count(State.FLEE_LANE) + _states.count(State.FLEE_DOOR)


func npc(i: int) -> Node3D:
	return _npcs[i]


func anim(i: int) -> AnimationPlayer:
	return _anims[i]
