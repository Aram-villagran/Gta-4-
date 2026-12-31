extends RefCounted
## Flujo de muerte, cámara lenta, ragdoll y reaparición del jugador.
## Sin class_name: se importa mediante preload().

const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
const StreetClothes := preload("res://scripts/pedestrian/npc_street_clothes.gd")
const GroundGate := preload("res://scripts/world/ground_gate.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")

## Banqueta donde se reaparece en cada sector, en el orden de CorridorMap.Sector.
const CLINICS: Array[Vector3] = [Map.SPAWN + Vector3(0.0, 0.8, 0.0), Vector3(24.0, 0.95, 720.0),
	Vector3(75.0, 1.1, -4157.4), Vector3(75.0, 1.1, -5157.4)]


static func die(player: CharacterBody3D, impulse: Vector3 = Vector3.ZERO) -> void:
	player._dead = true
	player.health = 0.0
	player.clear_shield()
	player.active = false
	player.set_collision_enabled(false)
	player.visible = false
	GlobalSignals.is_player_dead = true
	spawn_ragdoll(player, impulse)
	var bullet: Node = player.get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("set_death_slowmo"):
		bullet.set_death_slowmo(true)
	else:
		Engine.time_scale = player.DEATH_TIME_SCALE
	var tree: SceneTree = player.get_tree()
	tree.create_timer(player.DEATH_SLOWMO, true, false, true).timeout.connect(
		player._end_death_slowmo)
	tree.create_timer(player.RESPAWN_DELAY, true, false, true).timeout.connect(
		player._respawn)


static func spawn_ragdoll(player: CharacterBody3D, impulse: Vector3) -> void:
	var push: Vector3 = impulse * 0.35 + Vector3.UP * 2.0
	if push.length() > 12.0:
		push = push.normalized() * 12.0
	var tree: SceneTree = player.get_tree()
	player._ragdoll = RagdollSpawner.spawn(tree.root,
		Transform3D(Basis(), player.global_position + Vector3.UP * 0.9),
		null, push, player.DEATH_SLOWMO + player.RESPAWN_DELAY + 2.0, 0)
	if player._visual != null and player._ragdoll != null:
		StreetClothes.mirror(player._visual, player._ragdoll)
	var rig: Node = tree.get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target") and player._ragdoll != null:
		rig.set_target(player._ragdoll, false)


## También se aplica si ya revivió: de lo contrario la cámara lenta quedaría fija.
static func end_slowmo(player: CharacterBody3D) -> void:
	var bullet: Node = player.get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("set_death_slowmo"):
		bullet.set_death_slowmo(false)
	else:
		Engine.time_scale = 1.0


static func clear_ragdoll(player: CharacterBody3D) -> void:
	if player._ragdoll != null and is_instance_valid(player._ragdoll):
		player._ragdoll.queue_free()
	player._ragdoll = null


## Reaparición en la clínica de la ciudad donde cayó: 100 % de salud, en la banqueta.
static func respawn(player: CharacterBody3D) -> void:
	if not player.is_inside_tree():
		return
	if not player._dead:
		clear_ragdoll(player)
		return
	clear_ragdoll(player)
	var bullet: Node = player.get_node_or_null("/root/BulletTime")
	if bullet != null and bullet.has_method("reset_on_respawn"):
		bullet.reset_on_respawn()
	else:
		Engine.time_scale = 1.0
	var at := CLINICS[Map.sector_at(player.global_position.z)]
	GroundGate.settle(player.get_tree(), at)
	player.global_position = at
	player.reset_physics_interpolation()
	player.velocity = Vector3.ZERO
	player.visible = true
	player.set_collision_enabled(true)
	player.revive()
	if WantedManager != null:
		WantedManager.set_stars(0)
	if GlobalMoney != null and GlobalMoney.money > 0:
		GlobalMoney.spend(mini(player.MEDICAL_FEE, GlobalMoney.money))
	GlobalSignals.is_player_dead = false
	GlobalSignals.emit_player_respawned()
	var rig: Node = player.get_tree().get_first_node_in_group("camera")
	if rig != null and rig.has_method("set_target"):
		rig.set_target(player, false)
