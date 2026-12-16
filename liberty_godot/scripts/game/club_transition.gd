extends RefCounted
## Transición de entrada y salida del club nocturno The Triangle.

const CLUB_BUILD_Y := -200.0


static func enter(host: Node3D, club_scene: PackedScene, existing_club: Node3D,
		player: Node3D, camera_rig: Node3D, hud: Node) -> Node3D:
	var club := existing_club
	if club == null:
		club = club_scene.instantiate() as Node3D
		club.position = Vector3(0.0, CLUB_BUILD_Y, 0.0)
		host.add_child(club)
		club.call("setup", player)
		club.set_process(false)
	club.set_process(true)
	club.call("set_music_active", true)
	player.visible = true
	player.set(&"active", true)
	player.call("set_collision_enabled", true)
	player.global_position = club.global_position + Vector3(0.0, 1.2, 10.0)
	player.set(&"velocity", Vector3.ZERO)
	camera_rig.call("set_target", player, false)
	GlobalSignals.emit_enter_interior("club")
	hud.call("set_prompt", "E — Salir del club")
	return club


static func exit(club: Node3D, player: Node3D, return_pos: Vector3,
		hud: Node) -> void:
	if club != null:
		club.set_process(false)
		club.call("set_music_active", false)
	player.global_position = return_pos
	player.set(&"velocity", Vector3.ZERO)
	GlobalSignals.emit_exit_interior()
	hud.call("set_prompt", "")
