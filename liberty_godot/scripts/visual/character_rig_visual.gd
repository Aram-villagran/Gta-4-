extends Node3D
## Humanoide Quaternius rigueado: Model + AnimationPlayer + AnimationTree.
## El AnimationTree mueve la locomoción con un BlendSpace1D y el AnimationPlayer
## reproduce las acciones puntuales. El rol decide el tinte de la ropa.

@export var role := "civil"

const MALE_MODEL := "res://assets/quaternius/universal_base_characters/Superhero_Male_FullBody.gltf"
const FEMALE_MODEL := "res://assets/quaternius/universal_base_characters/Superhero_Female_FullBody.gltf"
const ANIM_SOURCE := "res://assets/quaternius/universal_animation_library/UAL1_Standard.glb"
const LIBRARY_NAME := "rig"
## En un BlendSpace1D raíz Godot no antepone el nombre del nodo al parámetro.
const BLEND_PATH := "parameters/blend_position"
const TARGET_HEIGHT := 1.8
## Velocidad de suelo (m/s) de cada clip, medida en la bola del pie al apoyar.
const WALK_NATURAL := 0.92
const JOG_NATURAL := 5.77
const SPRINT_NATURAL := 8.88
## Curva medida (mezcla → m/s): la sincronía cíclica no mezcla de forma lineal.
const BLEND_POSITIONS: Array[float] = [-1.0, 0.0, 0.5, 1.0, 1.5, 2.0]
const BLEND_SPEEDS: Array[float] = [0.0, WALK_NATURAL, 3.07, JOG_NATURAL, 7.02, SPRINT_NATURAL]
## Por debajo de esta rapidez el árbol no se escala: el Idle suena a su ritmo.
const SPEED_SCALE_MIN := 0.2
const BLEND_SMOOTH := 8.0
const STATE_CLIPS := {
	"aim": "Pistol_Aim_Neutral", "crouch": "Crouch_Idle", "jump": "Jump",
	"land": "Jump_Land", "enter_car": "Sitting_Enter", "exit_car": "Sitting_Exit",
	"drive": "Driving", "reload": "Pistol_Reload",
}
const HOLD_STATES: Array[String] = ["aim", "crouch", "jump", "drive"]
## Clips que deben congelarse al terminar en lugar de repetirse.
const ONE_SHOT_CLIPS: Array[String] = ["Jump_Land", "Sitting_Enter", "Sitting_Exit", "Pistol_Reload"]
const BASE_BLEND := {"idle": -1.0, "walk": 0.0, "run": 2.0}
## Tintes suaves: cada canal queda entre 0.75 y 1.15 del color original.
const CIVIL_TINTS: Array[Color] = [
	Color(1.08, 0.88, 0.82), Color(0.82, 1.02, 1.12), Color(1.1, 1.02, 0.8),
	Color(0.86, 1.08, 0.86), Color(1.02, 0.88, 1.08), Color(0.95, 0.95, 0.95),
]
const OFFICER_TINT := Color(0.34, 0.42, 0.85)
const PLAYER_TINT := Color(1.0, 1.0, 1.0)
const RigLod := preload("res://scripts/visual/rig_lod.gd")

static var _shared_library: AnimationLibrary = null

var _model: Node3D = null
var _player: AnimationPlayer = null
var _tree: AnimationTree = null
var _skeleton: Skeleton3D = null
var _body_material: Material = null
var _blend := -1.0
var _speed := 0.0
var _sprinting := false
var _forced := false
var _forced_blend := -1.0
var _external_speed := 0.0
var _has_external := false
var _action := ""
var _action_left := 0.0
var _tree_off := false
var _lod := 0
var _lod_t := 0.0
var _paso := 0.0
var _stride := 1.0  # cadencia del peatón (NpcVarietySolver), fijada al vestirlo
func _ready() -> void: _build()
func get_body_material() -> Material: return _body_material
func has_rig() -> bool:
	return _model != null and _skeleton != null and _tree != null and _tree.tree_root is AnimationNodeBlendSpace1D
func rig_bone_count() -> int:
	return _skeleton.get_bone_count() if _skeleton != null else 0
func blend_position() -> float:
	return float(_tree.get(BLEND_PATH)) if _tree != null else _blend
func clip_names() -> Array[String]:
	var names: Array[String] = []
	var library := _library()
	if library != null:
		for clip in library.get_animation_list():
			names.append(String(clip))
	return names
func play_state(nombre: String) -> void:
	if _tree == null: return
	if BASE_BLEND.has(nombre):
		_release_action()
		_forced = true
		_forced_blend = float(BASE_BLEND[nombre])
		return
	var state := _state_for(nombre)
	if state.is_empty():
		return
	_start_action(state, 0.0 if state in HOLD_STATES else _clip_length(state))
## El controlador dice si corre: el paseo va con el clip Walk exacto y el
## esprint con la tabla medida (Jog → Sprint).
func set_locomotion(speed_ms: float, sprinting := false) -> void:
	_external_speed = maxf(speed_ms, 0.0)
	_has_external = true; _forced = false; _sprinting = sprinting

## Los tres estados de acción con mantener/liberar comparten esta ayuda.
func _toggle(state: String, activo: bool) -> void:
	if activo:
		# Apuntar agachado lo resuelve el IK de brazos, no el clip completo.
		if state == "aim" and _action == "crouch": return
		play_state(state)
	elif _action == state:
		_release_action()
func set_aiming(activo: bool) -> void: _toggle("aim", activo)
func set_crouched(activo: bool) -> void: _toggle("crouch", activo)
func set_driving(activo: bool) -> void: _toggle("drive", activo)
func set_reloading(duracion: float) -> void:
	_start_action("reload", duracion if duracion > 0.0 else _clip_length("reload"))
func set_in_air(activo: bool) -> void:
	if activo:
		play_state("jump")
	elif _action == "jump":
		play_state("land")
## Impulso de despegue y recuperación de aterrizaje con su propia duración.
func set_jump_impulse(duracion: float) -> void: _start_action("jump", maxf(duracion, 0.01))
func set_landing(duracion: float) -> void: _start_action("land", maxf(duracion, 0.01))
func current_action() -> String: return _action
func _build() -> void:
	var packed := load(FEMALE_MODEL if _is_female() else MALE_MODEL) as PackedScene
	if packed == null: return
	_model = packed.instantiate() as Node3D
	_model.name = "Model"
	add_child(_model)
	_model.rotation.y = PI
	_fit_model()
	_apply_tint()
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_build_nodes()
	if _tree != null:
		_tree.set(BLEND_PATH, _blend)
func _is_female() -> bool:  # semilla del peatón (NpcAppearance): hash de su posición
	return role == "civil" and NpcAppearance.is_female(NpcAppearance.seed_of(get_parent()))

## Escala el modelo a 1,8 m y lo sube para que los pies queden en y = 0.
func _fit_model() -> void:
	var inverse := _model.global_transform.affine_inverse()
	var box := AABB()
	var found := false
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null: continue
		var local: AABB = (inverse * mesh_node.global_transform) * mesh_node.get_aabb()
		box = local if not found else box.merge(local); found = true
	if not found: return
	var factor := TARGET_HEIGHT / maxf(box.size.y, 0.01)
	_model.scale = Vector3.ONE * factor
	# Origen del cuerpo = centro de la cápsula: los pies, media altura abajo.
	_model.position.y = -box.position.y * factor - TARGET_HEIGHT * 0.5

## Duplica los materiales de cada malla por personaje y los tiñe según el rol.
func _apply_tint() -> void:
	if role == "civil" and get_parent().is_in_group(&"pedestrians"): return  # pool de NpcAppearance
	var tint := _role_tint(); var largest := -1.0; var fallback: Material = null
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null: continue
		for surface in mesh_node.mesh.get_surface_count():
			var source := mesh_node.get_active_material(surface)
			if source == null: source = mesh_node.mesh.surface_get_material(surface)
			if source == null: continue
			var material := source.duplicate() as Material
			if material is StandardMaterial3D: (material as StandardMaterial3D).albedo_color *= tint
			mesh_node.set_surface_override_material(surface, material)
			fallback = material if fallback == null else fallback
		var size := mesh_node.get_aabb().size
		var volume := size.x * size.y * size.z
		if volume > largest:
			largest = volume
			_body_material = mesh_node.get_surface_override_material(0)
	if _body_material == null: _body_material = fallback
func _role_tint() -> Color:
	if role == "officer": return OFFICER_TINT
	if role == "player": return PLAYER_TINT
	return CIVIL_TINTS[posmod(str(global_position.round()).hash(), CIVIL_TINTS.size())]
func _build_nodes() -> void:
	_player = AnimationPlayer.new(); _player.name = "AnimationPlayer"; add_child(_player)
	_player.root_node = NodePath("../Model"); _player.add_animation_library(LIBRARY_NAME, _library())
	_tree = AnimationTree.new(); _tree.name = "AnimationTree"; add_child(_tree)
	_tree.root_node = NodePath("../Model"); _tree.add_animation_library(LIBRARY_NAME, _library())
	var space := AnimationNodeBlendSpace1D.new(); space.resource_name = "locomotion"
	for point in [["Idle", -1.0], ["Walk", 0.0], ["Jog_Fwd", 1.0], ["Sprint", 2.0]]:
		var blend := AnimationNodeAnimation.new()
		blend.animation = "%s/%s" % [LIBRARY_NAME, point[0]]
		space.add_blend_point(blend, point[1], -1, point[0])
	# Fases a un ciclo común: sin esto, al mezclar las piernas se cruzan.
	space.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	_tree.tree_root = space
	# El árbol avanza a mano para escalar su velocidad con la rapidez real.
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true

## Librería compartida: el GLB se instancia una sola vez y se duplican sus
## animaciones para no tocar nunca los recursos importados.
static func _library() -> AnimationLibrary:
	if _shared_library != null:
		return _shared_library
	var packed := load(ANIM_SOURCE) as PackedScene
	if packed == null: return null
	var root := packed.instantiate()
	var source := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var library := AnimationLibrary.new()
	if source != null:
		var imported := source.get_animation_library("")
		for clip in imported.get_animation_list():
			var copy := imported.get_animation(clip).duplicate()
			if clip in ONE_SHOT_CLIPS: copy.loop_mode = Animation.LOOP_NONE
			library.add_animation(clip, copy)
	root.free()
	_shared_library = library
	return _shared_library
func _state_for(nombre: String) -> String:
	if STATE_CLIPS.has(nombre): return nombre
	return "reload" if nombre.begins_with("reload_") else ""
func _start_action(state: String, seconds: float) -> void:
	_action = state; _action_left = seconds; _forced = false
	_player.speed_scale = 1.0
	_player.play("%s/%s" % [LIBRARY_NAME, STATE_CLIPS[state]], 0.15)
	_tree.active = false
	if _tree_off: _player.pause()
func _release_action() -> void:
	if _action.is_empty(): return
	_action = ""; _action_left = 0.0
	_player.stop()
	if not _tree_off: _tree.active = true
func _clip_length(state: String) -> float:
	var clip: String = STATE_CLIPS.get(state, ""); var library := _library()
	if library == null or clip.is_empty() or not library.has_animation(clip): return 1.0
	return library.get_animation(clip).length
## Posición de mezcla para una rapidez real: inversa de la curva medida.
func _speed_blend(speed: float) -> float:
	return _tabla(BLEND_SPEEDS, BLEND_POSITIONS, clampf(speed, 0.0, SPRINT_NATURAL))
## Mezcla objetivo: el paseo fija el Walk (0) y solo el reposo baja al Idle (-1);
## con esprint manda la tabla medida para repartir Jog y Sprint.
func _blend_objetivo() -> float:
	if _forced: return _forced_blend
	if _sprinting: return _speed_blend(_speed)
	return lerpf(-1.0, 0.0, clampf(_speed / WALK_NATURAL, 0.0, 1.0))
## m/s que implica la pose mezclada actual; escala su reproducción sin patinar.
func _natural_speed(blend: float) -> float:
	return _tabla(BLEND_POSITIONS, BLEND_SPEEDS, clampf(blend, -1.0, 2.0))
## Interpolación lineal de una tabla de dos columnas crecientes.
static func _tabla(x: Array, y: Array, valor: float) -> float:
	for i in range(1, x.size()):
		if valor > float(x[i]): continue
		var t := inverse_lerp(float(x[i - 1]), float(x[i]), valor)
		return lerpf(float(y[i - 1]), float(y[i]), clampf(t, 0.0, 1.0))
	return float(y[y.size() - 1])
## Niveles de 2C (cerca pleno, 40-80 m a 30 Hz, lejos parado) más cámara: rig_lod.gd.
func _actualizar_lod() -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var d := global_position.distance_to(p.global_position) if p != null else 0.0
	_lod = RigLod.nivel(self, d, _action.is_empty()); _lod_t = RigLod.arranque(_lod, d)
	if _action.is_empty(): _tree.active = d <= SimLevels.RANGO_SIMPLIFICADO and not _tree_off
func _tick_action(delta: float) -> void:
	if _action_left <= 0.0:
		return
	_action_left -= delta
	if _action_left <= 0.0:
		_release_action()
func _process(delta: float) -> void:
	if _tree == null: return
	var body := get_parent()
	_lod_t += delta
	if _lod_t >= RigLod.PERIODO: _actualizar_lod()
	if _lod >= SimLevels.INTERVAL: return
	if _lod == SimLevels.SIMPLIFIED:
		_paso += delta
		if _paso < 0.034: return
		delta = _paso; _paso = 0.0
	if body is CharacterBody3D and not (body as CharacterBody3D).is_physics_processing():
		if not _tree_off:
			_tree_off = true
			_tree.active = false
			_player.pause()
		return
	if _tree_off:
		_tree_off = false
		if _action.is_empty(): _tree.active = true
		else: _player.play()
	if body is CharacterBody3D:
		var velocity := (body as CharacterBody3D).velocity
		_speed = Vector2(velocity.x, velocity.z).length()
	if _has_external:
		_speed = maxf(_speed, _external_speed)
	var target := _blend_objetivo()
	_blend = lerpf(_blend, target, 1.0 - exp(-BLEND_SMOOTH * delta))
	_tree.set(BLEND_PATH, _blend)
	# El ciclo se escala con la velocidad que implica la pose mezclada: la planta
	# del pie de apoyo recorre el suelo a la misma velocidad que el jugador.
	var factor := 1.0 if _speed <= SPEED_SCALE_MIN else \
		clampf(_speed / maxf(_natural_speed(_blend), 0.6), 0.5, 2.0) * _stride
	if _action.is_empty():
		_player.speed_scale = factor
		_tree.active = true
		_tree.advance(delta * factor)
	_tick_action(delta)
