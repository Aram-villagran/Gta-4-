extends RefCounted
## Animaciones de balancín para peatones: caminar y correr. Se registran en el
## AnimationPlayer de la escena como pistas de posición vertical del Visual.

static func attach(animation_player: AnimationPlayer) -> void:
	animation_player.root_node = NodePath("..")
	var lib := AnimationLibrary.new()
	lib.add_animation("walk", _make_bob(1.0, 0.06))
	lib.add_animation("run", _make_bob(0.55, 0.12))
	animation_player.add_animation_library("", lib)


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
