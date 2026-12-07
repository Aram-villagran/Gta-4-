extends Area3D
## Tira de clavos en la calle: al pasar un vehículo le revienta una llanta.
## Los clavos se generan proceduralmente y usan el metal PBR compartido.

const LENGTH := 3.2
const WIDTH := 0.55

var _hits := 0


func _ready() -> void:
	add_to_group("spike_strips")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	_build_mesh()
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, 0.25, LENGTH)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.05, 0.0)
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _build_mesh() -> void:
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(WIDTH, 0.05, LENGTH)
	# La tira se recoloca: UV de malla en la base y en los clavos.
	var base_material := PbrMaterials.metal_uv(2.0).duplicate() as StandardMaterial3D
	base_material.albedo_color = Color(0.08, 0.08, 0.09)
	base_mesh.material = base_material
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.02, 0.0)
	add_child(base)

	var spike_material := PbrMaterials.metal_uv(2.0).duplicate() as StandardMaterial3D
	spike_material.albedo_color = Color(0.6, 0.62, 0.66)
	for i in 14:
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.045
		cone.height = 0.16
		cone.radial_segments = 6
		cone.material = spike_material
		spike.mesh = cone
		spike.position = Vector3(
			randf_range(-WIDTH * 0.35, WIDTH * 0.35), 0.11,
			randf_range(-LENGTH * 0.45, LENGTH * 0.45))
		add_child(spike)


func _on_body_entered(body) -> void:
	if not body.is_in_group("vehicles"):
		return
	var extras = body.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("blow_random_tire"):
		if extras.blow_random_tire() >= 0:
			_hits += 1


func hit_count() -> int:
	return _hits
