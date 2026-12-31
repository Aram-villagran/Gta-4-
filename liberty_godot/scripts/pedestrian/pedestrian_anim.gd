extends RefCounted
## Animaciones de balancín para peatones: caminar y correr. Se registran en el
## AnimationPlayer de la escena como pistas de posición vertical del Visual.

static func attach(animation_player: AnimationPlayer) -> void:
	animation_player.root_node = NodePath("..")
	# Con rig, el rebote lo pone el BlendSpace1D: pistas planas y reproductor parado,
	# que si no reescribe la altura de la figura en cada cuadro.
	var body := animation_player.get_parent()
	var visual = body.get_node_or_null("Visual") if body != null else null
	var rigged: bool = visual != null and visual.has_method("has_rig") and visual.has_rig()
	var lib := AnimationLibrary.new()
	lib.add_animation("walk", _make_bob(1.0, 0.0 if rigged else 0.06))
	lib.add_animation("run", _make_bob(0.55, 0.0 if rigged else 0.12))
	animation_player.add_animation_library("", lib)
	animation_player.active = not rigged


static func _make_bob(duration: float, height: float) -> Animation:
	var anim := Animation.new()
	anim.length = duration
	anim.loop_mode = Animation.LOOP_LINEAR
	var track := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(track, NodePath("Visual:position:y"))
	anim.track_insert_key(track, 0.0, 0.0)
	anim.track_insert_key(track, duration * 0.5, height)
	anim.track_insert_key(track, duration, 0.0)
	return anim
