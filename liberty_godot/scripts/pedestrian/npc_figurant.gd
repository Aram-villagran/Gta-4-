extends "res://scripts/pedestrian/pedestrian_ai.gd"
## Figurante de banqueta: el peatón de siempre con ropa de calle y un puesto fijo
## (platica, espera, come o repara). Atropellos, golpes, charla, huida, muerte y
## ragdoll son los de pedestrian_ai.gd. Al huir deja el puesto y sigue como un
## peatón más hasta que npc_street_life.gd lo recoloca fuera de la vista.
##
## Vive en su propio grupo: SimDirector movería a pie a los del grupo
## "pedestrians" lejanos y las pruebas y la tormenta cuentan esa población.
## shortcut: no llaman a la policía por un disparo ni sirven de escudo humano
## (witness_system.gd y human_shield.gd solo miran ese grupo), ampliarlo allí si
## el jugador lo echa en falta.

const SpotProps := preload("res://scripts/pedestrian/npc_spot_props.gd")
const RigLod := preload("res://scripts/visual/rig_lod.gd")
const GROUP := &"npc_figurants"
const EAT_CLIP := &"Idle_Torch"
const TURN_RATE := 6.0
const FAR := 25.0
const FAR_EVERY := 3
## Segundos que se deja en el suelo a un inconsciente para que llegue la ambulancia.
const DOWN_TIME := 40.0

var posed := false
var _yaw := 0.0
var _down_until := 0
var _meal: Node3D = null
var _clips: AnimationPlayer = null


func _ready() -> void:
	super()
	remove_from_group(&"pedestrians")
	add_to_group(GROUP)
	_clips = _mesh_instance.get(&"_player")
	_meal = SpotProps.taco(_mesh_instance.get_node(^"Model"))


func _physics_process(delta: float) -> void:
	if not posed:
		super(delta)
		return
	# Quieto y lejos del jugador le basta con 20 Hz.
	if _player_ref != null and (Engine.get_physics_frames() + get_index()) % FAR_EVERY != 0 \
			and global_position.distance_squared_to(_player_ref.global_position) > FAR * FAR:
		return
	if has_meta(&"melee_t") and MeleeReactions.tick(self, delta): return
	if has_meta(&"talk_t") and NpcTalk.tick(self, delta): return
	rotation.y = lerp_angle(rotation.y, _yaw, minf(TURN_RATE * delta, 1.0))
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, 0.0)
	if PedKinematics.move(self, delta, _pk): _check_vehicle_impact()


## Ocupa un puesto: `at` en el suelo, mirando a `look`, con un clip en bucle.
func take_post(at: Vector3, look: Vector3, clip: StringName) -> void:
	_leave_post()
	_restore()
	visible = true
	_player_ref = get_tree().get_first_node_in_group(&"player")
	global_position = at + Vector3.UP * FOOT_TO_CENTER
	_yaw = atan2(at.x - look.x, at.z - look.z)
	rotation.y = _yaw
	NpcAppearance.refresh_district(self)
	_meal.visible = clip == EAT_CLIP
	_hold(clip)
	posed = true


## Detiene el clip lejos o fuera de cámara, con el criterio del rig que camina.
func update_lod(distance: float) -> void:
	if posed:
		RigLod.sombra(_mesh_instance, distance)
		_clips.active = RigLod.nivel(_mesh_instance, distance, true) < SimLevels.INTERVAL


func is_animated() -> bool:
	return _clips.active


## ¿Se le puede recolocar? No mientras habla, huye, cae o su cuerpo está a la vista.
func is_idle() -> bool:
	if has_meta(&"melee_t") or has_meta(&"talk_t"):
		return false
	if _state == "dead":
		return _buried
	if _state == "downed":
		return Time.get_ticks_msec() > _down_until
	return _state == "walk"


func knock_down(impulse: Vector3 = Vector3.ZERO, by_player: bool = false) -> void:
	_leave_post()
	_down_until = Time.get_ticks_msec() + int(DOWN_TIME * 1000.0)
	super(impulse, by_player)


func die(impulse: Vector3, from_player: bool) -> void:
	_leave_post()
	super(impulse, from_player)


func _start_flee() -> void:
	_leave_post()
	super()


## Mantiene un clip del rig como una acción sin duración. character_rig_visual
## no expone clips sueltos y está en su límite de líneas.
func _hold(clip: StringName) -> void:
	_mesh_instance.set(&"_action", "pose")
	_mesh_instance.set(&"_action_left", 0.0)
	_clips.speed_scale = 1.0
	_clips.play("rig/%s" % clip, 0.15)
	# Desfase propio: dos figurantes con el mismo clip no se mueven a la par.
	_clips.seek(float(get_index() % 5) * 0.4)
	(_mesh_instance.get(&"_tree") as AnimationTree).active = false


func _leave_post() -> void:
	if not posed:
		return
	posed = false
	_meal.visible = false
	_clips.active = true
	_mesh_instance.call(&"_release_action")
