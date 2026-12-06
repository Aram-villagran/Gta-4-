extends StaticBody3D
## Ventanal de planta baja: se rompe de un disparo y estalla en fragmentos
## físicos que caen a la acera.

const SHARD_COUNT := 9
const SHARD_LIFETIME := 8.0

var _broken := false


func _ready() -> void:
	add_to_group("breakable_windows")


func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	smash()


func smash() -> void:
	if _broken:
		return
	_broken = true
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", true)
	visible = false
	_spawn_shards()


func _spawn_shards() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.75, 0.9, 0.5)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.4
	glass.roughness = 0.1
	for i in SHARD_COUNT:
		var shard := RigidBody3D.new()
		shard.mass = 0.4
		shard.linear_damp = 0.4
		var size := Vector3(randf_range(0.08, 0.3), randf_range(0.08, 0.28), 0.03)
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = glass
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		shard.add_child(instance)
		var shape := BoxShape3D.new()
		shape.size = size
		var collision := CollisionShape3D.new()
		collision.shape = shape
		shard.add_child(collision)
		tree.root.add_child(shard)
		shard.global_transform = global_transform * Transform3D(
			Basis(), Vector3(randf_range(-0.8, 0.8), randf_range(-0.5, 0.5), 0.0))
		shard.linear_velocity = Vector3(
			randf_range(-3.0, 3.0), randf_range(0.5, 3.5), randf_range(-2.0, 2.0))
		shard.angular_velocity = Vector3(
			randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		var timer := Timer.new()
		timer.wait_time = SHARD_LIFETIME
		timer.one_shot = true
		timer.timeout.connect(shard.queue_free)
		shard.add_child(timer)
		timer.start()


func is_broken() -> bool:
	return _broken
