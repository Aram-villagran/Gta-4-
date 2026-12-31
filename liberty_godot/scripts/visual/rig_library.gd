extends RefCounted
## Recursos de animación comunes a todos los personajes del rig de Quaternius: la
## librería de clips y el espacio de mezcla de la locomoción.

const ANIM_SOURCE := "res://assets/quaternius/universal_animation_library/UAL1_Standard.glb"
const LIBRARY_NAME := "rig"
## Clips que deben congelarse al terminar en lugar de repetirse.
const ONE_SHOT_CLIPS: Array[String] = ["Jump_Land", "Sitting_Enter", "Sitting_Exit", "Pistol_Reload"]
const GAIT := {"Idle": -1.0, "Walk": 0.0, "Jog_Fwd": 1.0, "Sprint": 2.0}

static var _shared: AnimationLibrary = null


## Librería compartida: el GLB se instancia una sola vez y se duplican sus
## animaciones para no tocar nunca los recursos importados.
static func shared() -> AnimationLibrary:
	if _shared != null:
		return _shared
	var packed := load(ANIM_SOURCE) as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var source := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var library := AnimationLibrary.new()
	if source != null:
		var imported := source.get_animation_library("")
		for clip in imported.get_animation_list():
			var copy := imported.get_animation(clip).duplicate()
			if clip in ONE_SHOT_CLIPS:
				copy.loop_mode = Animation.LOOP_NONE
			library.add_animation(clip, copy)
	root.free()
	_shared = library
	return _shared


## Raíz del AnimationTree de cada personaje: de quieto a esprint.
static func locomotion() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.resource_name = "locomotion"
	for clip: String in GAIT:
		var blend := AnimationNodeAnimation.new()
		blend.animation = "%s/%s" % [LIBRARY_NAME, clip]
		space.add_blend_point(blend, GAIT[clip], -1, clip)
	# Fases a un ciclo común: sin esto, al mezclar las piernas se cruzan.
	space.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	return space
