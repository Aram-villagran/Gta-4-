extends Node
## Animación procedimental del peatón. Es el único dueño del rumbo (yaw) al
## caminar o huir, sincroniza la zancada con la tabla medida del rig y, de cerca,
## añade respiración en reposo y giro suave de cabeza y torso.
## Se cuelga del CharacterBody3D como hijo "PedAnimator" con attach(). El frente
## del cuerpo es -Z: el Model del rig está girado PI.

const NODE_NAME := "PedAnimator"
const SCRIPT_PATH := "res://scripts/pedestrian/ped_animator.gd"
## Por debajo de esta rapidez horizontal (m/s) ni se gira ni se camina: así no
## pelea con _face_point de los roles, que paran al peatón y lo encaran.
const TURN_MIN_SPEED := 0.3
## Suavizado exponencial del rumbo (1/s) y tope de velocidad angular (rad/s).
const TURN_SMOOTH := 12.0
const TURN_MAX_RATE := 8.0
const SPEED_SMOOTH := 10.0
## Respiración y mirada solo a menos de 35 m y con el rig en LOD FULL.
const DETAIL_RANGE := 35.0
const DETAIL_PERIOD := 0.25
## Mirada al jugador: a menos de 8 m y por delante (coseno mínimo del ángulo).
const GLANCE_RANGE := 8.0
const GLANCE_DOT := 0.25
## Límites en radianes: cabeza ±50°, columna ±15°. La columna toma un 30 %.
const HEAD_LIMIT := 0.8727
const SPINE_LIMIT := 0.2618
const SPINE_SHARE := 0.3
const LOOK_SMOOTH := 7.0
## Respiración: ~1,5° de pecho a 0,25 Hz con fase propia por peatón.
const BREATH_AMP := 0.026
const BREATH_HZ := 0.25

var _body: CharacterBody3D = null
var _visual: Node3D = null
var _mod: LookModifier = null
var _player: Node3D = null
var _has_state := false
var _has_loco := false
var _speed := 0.0
var _detail_t := 0.0
var _detail := false
var _down := false


## Crea (una sola vez) el hijo "PedAnimator" del peatón y lo devuelve.
static func attach(body: CharacterBody3D) -> Node:
	var existing := body.get_node_or_null(NODE_NAME)
	if existing != null:
		return existing
	var animator := Node.new()
	animator.name = NODE_NAME
	animator.set_script(load(SCRIPT_PATH))
	body.add_child(animator)
	return animator


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	if _body == null:
		set_physics_process(false)
		return
	_has_state = _body.has_method(&"get_state")
	_visual = _body.get_node_or_null("Visual") as Node3D
	_has_loco = _visual != null and _visual.has_method(&"set_locomotion")
	# Reparte entre peatones la consulta periódica de distancia y LOD.
	_detail_t = randf() * DETAIL_PERIOD
	var skeleton: Skeleton3D = null
	if _visual != null:
		skeleton = _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	_mod = LookModifier.new()
	_mod.name = "PedLook"
	_mod.setup(skeleton, _body)
	_mod.active = false
	skeleton.add_child(_mod)


func _physics_process(delta: float) -> void:
	# Sin física (muerto, nivel INTERVAL de sim_director): no se toca nada.
	if not _body.is_physics_processing():
		_fade_out(true)
		return
	var state: String = _body.call(&"get_state") if _has_state else ""
	if state == "downed" or state == "dead":
		_speed = 0.0
		if not _down:
			_down = true
			# Tendido no debe seguir corriendo con el impulso del atropello.
			if _visual != null and _visual.has_method(&"play_state"):
				_visual.call(&"play_state", "idle")
		_fade_out(false)
		return
	_down = false
	var horizontal := Vector2(_body.velocity.x, _body.velocity.z).length()
	var moving := horizontal > TURN_MIN_SPEED
	_speed = lerpf(_speed, horizontal if moving else 0.0, 1.0 - exp(-SPEED_SMOOTH * delta))
	# Con sprinting=true el rig usa su tabla Walk→Jog→Sprint: sin patinar.
	if _has_loco:
		_visual.call(&"set_locomotion", _speed, true)
	var lag := _turn_to(_body.velocity, delta) if moving else 0.0
	_detail_t -= delta
	if _detail_t <= 0.0:
		_detail_t = DETAIL_PERIOD
		_detail = _near()
	if _mod == null:
		return
	if not _detail:
		_fade_out(false)
		return
	_mod.active = true
	_mod.look_target = _look_angle(lag)
	_mod.breath_target = 1.0 - smoothstep(0.15, 0.6, _speed)


## Lo llama sim_director.gd al sacar al peatón del anillo de física.
func settle() -> void:
	_fade_out(true)


## Gira el cuerpo hacia su avance y devuelve el ángulo que aún le falta.
func _turn_to(v: Vector3, delta: float) -> float:
	var diff := wrapf(atan2(-v.x, -v.z) - _body.rotation.y, -PI, PI)
	var max_step := TURN_MAX_RATE * delta
	var step := clampf(diff * (1.0 - exp(-TURN_SMOOTH * delta)), -max_step, max_step)
	_body.rotation.y = wrapf(_body.rotation.y + step, -PI, PI)
	return diff - step


## Cerca del jugador y con el rig a plena frecuencia (sin jugador cuenta como
## cerca, igual que el LOD del rig).
func _near() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if _player != null and _body.global_position.distance_squared_to(
			_player.global_position) > DETAIL_RANGE * DETAIL_RANGE:
		return false
	var lod: Variant = _visual.get(&"_lod") if _visual != null else null
	return lod == null or int(lod) == SimLevels.FULL


## Ángulo de mirada relativo al cuerpo (rad, + = izquierda). El rumbo de la
## velocidad que el cuerpo aún no alcanzó anticipa el giro, el jugador cercano
## y por delante lo sustituye con una mirada.
func _look_angle(lag: float) -> float:
	if _player == null or not is_instance_valid(_player):
		return lag
	var to_player := _player.global_position - _body.global_position
	to_player.y = 0.0
	var dist_sq := to_player.length_squared()
	if dist_sq > GLANCE_RANGE * GLANCE_RANGE or dist_sq < 0.01:
		return lag
	var forward := -_body.global_basis.z
	forward.y = 0.0
	var dir := to_player / sqrt(dist_sq)
	var cos_angle := forward.dot(dir)
	if cos_angle < GLANCE_DOT:
		return lag
	return atan2(forward.cross(dir).y, cos_angle)


## Lleva mirada y respiración a cero y apaga el modificador al llegar, de golpe
## si el cuerpo ya no se procesa (el rig tampoco se actualiza entonces).
func _fade_out(snap: bool) -> void:
	if _mod == null or not _mod.active:
		return
	_mod.look_target = 0.0
	_mod.breath_target = 0.0
	if snap or _mod.settled():
		_mod.active = false
		_mod.reset()


## Modificador de huesos: giro de torso y cabeza alrededor de la vertical del
## mundo y respiración del pecho. Skeleton3D restaura la pose animada tras cada
## pasada de modificadores, así que los giros no se acumulan entre fotogramas.
class LookModifier extends SkeletonModifier3D:
	var look_target := 0.0
	var breath_target := 0.0
	var _body: Node3D = null
	var _look := 0.0
	var _breath := 0.0
	var _t := 0.0
	var _phase := 0.0
	## spine_02, spine_03, neck_01 y Head con sus padres, -1 si falta el hueso.
	var _bones := PackedInt32Array([-1, -1, -1, -1])
	var _parents := PackedInt32Array([-1, -1, -1, -1])

	func setup(skeleton: Skeleton3D, body: Node3D) -> void:
		_body = body
		_phase = randf() * TAU
		var names: Array[String] = ["spine_02", "spine_03", "neck_01", "Head"]
		for i in names.size():
			var bone := skeleton.find_bone(names[i])
			_bones[i] = bone
			_parents[i] = skeleton.get_bone_parent(bone) if bone >= 0 else -1

	func settled() -> bool:
		return absf(_look) < 0.002 and _breath < 0.01

	func reset() -> void:
		_look = 0.0
		_breath = 0.0

	func _process_modification_with_delta(delta: float) -> void:
		var skeleton := get_skeleton()
		if skeleton == null or _body == null:
			return
		var k := 1.0 - exp(-LOOK_SMOOTH * delta)
		_look = lerpf(_look, look_target, k)
		_breath = lerpf(_breath, breath_target, k * 0.4)
		_t = fmod(_t + delta, 1.0 / BREATH_HZ)
		var spine := clampf(_look * SPINE_SHARE, -SPINE_LIMIT, SPINE_LIMIT)
		var head := clampf(_look - spine, -HEAD_LIMIT, HEAD_LIMIT)
		var pitch := BREATH_AMP * _breath * sin(TAU * BREATH_HZ * _t + _phase)
		var to_skeleton := skeleton.global_basis.get_rotation_quaternion().inverse()
		var up := to_skeleton * Vector3.UP
		var side := to_skeleton * _body.global_basis.x
		# Los padres se leen antes de escribir: girar un ancestro sobre la
		# vertical no cambia la vertical vista desde sus hijos.
		var q0 := _parent_rotation(skeleton, 0)
		var q1 := _parent_rotation(skeleton, 1)
		var q2 := _parent_rotation(skeleton, 2)
		var q3 := _parent_rotation(skeleton, 3)
		_turn(skeleton, 0, q0, up, side, spine * 0.5, 0.0)
		_turn(skeleton, 1, q1, up, side, spine * 0.5, pitch)
		_turn(skeleton, 2, q2, up, side, head * 0.4, -pitch * 0.6)
		_turn(skeleton, 3, q3, up, side, head * 0.6, 0.0)

	func _parent_rotation(skeleton: Skeleton3D, i: int) -> Quaternion:
		if _bones[i] < 0 or _parents[i] < 0:
			return Quaternion.IDENTITY
		return skeleton.get_bone_global_pose(_parents[i]).basis.get_rotation_quaternion()

	## Gira el hueso `i` sobre la vertical (yaw) y el eje lateral del cuerpo
	## (pitch), ambos expresados en el espacio de su padre.
	func _turn(skeleton: Skeleton3D, i: int, parent_q: Quaternion, up: Vector3,
			side: Vector3, yaw: float, pitch: float) -> void:
		var bone := _bones[i]
		if bone < 0 or (yaw == 0.0 and pitch == 0.0):
			return
		var to_parent := parent_q.inverse()
		var rot := Quaternion((to_parent * up).normalized(), yaw)
		if pitch != 0.0:
			rot = Quaternion((to_parent * side).normalized(), pitch) * rot
		skeleton.set_bone_pose_rotation(bone, rot * skeleton.get_bone_pose_rotation(bone))
