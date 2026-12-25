extends RefCounted
## Flujo de muerte, desprendimiento de rehén, dinero, ragdoll y modo personaje del peatón.
## Sin class_name: se importa mediante preload().

const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
## Segundos que el nodo muerto sigue en escena (dura lo que su ragdoll).
const DEAD_FREE_TIME := 10.0


static func die(ped: CharacterBody3D, impulse: Vector3, from_player: bool,
		player_ref: Node, collision_shape: CollisionShape3D, mesh_instance: Node3D,
		animation_player: AnimationPlayer, money_min: int, money_max: int) -> void:
	# Un rehén vive colgado del jugador: el ragdoll y el dinero deben quedar en
	# el mundo, no seguir al portador cuando este se mueve o conduce.
	detach_from_holder(ped)

	# Soltar dinero físico
	var money_amount := randi_range(money_min, money_max)
	drop_money(ped, money_amount)

	# Desactivar modo personaje, activar ragdoll
	disable_character_mode(ped, collision_shape, mesh_instance, animation_player)
	spawn_ragdoll(ped, impulse, mesh_instance)
	# disable_character_mode() apaga _physics_process, así que _recycle()
	# (que libera a los muertos) ya no corre: se libera al acabar el ragdoll.
	# El figurante (npc_figurant.gd) es de un conjunto fijo: vuelve a él.
	ped.get_tree().create_timer(DEAD_FREE_TIME, false).timeout.connect(
		Callable(ped, &"bury") if ped.has_method(&"bury") else ped.queue_free)

	# Notificar al sistema de buscado si el jugador mató a un civil
	if from_player and player_ref != null and is_instance_valid(player_ref):
		GlobalSignals.emit_civilian_killed(player_ref)


static func drop_money(ped: CharacterBody3D, amount: int) -> void:
	var money_scene := load("res://scenes/combat/money_pickup.tscn") as PackedScene
	if money_scene == null:
		return
	var money := money_scene.instantiate()
	money.call("initialize", amount)
	world_parent(ped).add_child(money)
	if money is Node3D:
		(money as Node3D).global_position = ped.global_position + Vector3(
			randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5))


## Nodo del mundo donde deben vivir el ragdoll y el dinero del cadáver.
static func world_parent(ped: CharacterBody3D) -> Node:
	if ped.is_inside_tree():
		var scene := ped.get_tree().current_scene
		if scene != null:
			return scene
	var parent := ped.get_parent()
	return parent if parent != null else ped


## El escudo humano reparenta al peatón bajo el jugador: al morir hay que
## devolverlo a la escena antes de crear ragdoll y dinero.
static func detach_from_holder(ped: CharacterBody3D) -> void:
	var world := world_parent(ped)
	if world == ped or ped.get_parent() == world:
		return
	ped.reparent(world, true)


static func disable_character_mode(ped: CharacterBody3D,
		collision_shape: CollisionShape3D, mesh_instance: Node3D,
		animation_player: AnimationPlayer) -> void:
	ped.set_physics_process(false)
	animation_player.stop()
	if collision_shape:
		collision_shape.disabled = true
	if mesh_instance:
		mesh_instance.visible = false
	ped.collision_layer = 0
	ped.collision_mask = 0


static func spawn_ragdoll(ped: CharacterBody3D, impulse: Vector3,
		mesh_instance: Node3D) -> void:
	var material: Material = null
	if mesh_instance and mesh_instance.has_method("get_body_material"):
		material = mesh_instance.call("get_body_material") as Material
	var ragdoll := RagdollSpawner.spawn(
		world_parent(ped), ped.global_transform, material, impulse,
		DEAD_FREE_TIME, ped.get_meta(&"npc_female", -1),
		ped.get_meta(&"npc_body", Vector2.ONE))
	NpcAppearance.dress_ragdoll(ped, ragdoll)
	if ragdoll != null and ped.has_method(&"dress_ragdoll"):
		ped.call(&"dress_ragdoll", ragdoll)


static func enable_character_mode(ped: CharacterBody3D,
		collision_shape: CollisionShape3D, mesh_instance: Node3D,
		animation_player: AnimationPlayer) -> void:
	ped.set_physics_process(true)
	if collision_shape:
		collision_shape.disabled = false
	if mesh_instance:
		mesh_instance.visible = true
	ped.collision_layer = 4
	ped.collision_mask = 1
	animation_player.play("walk")
