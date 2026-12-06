extends Area3D
## Dinero recogible que cae al suelo cuando muere un peatón.

const PICKUP_RADIUS := 2.0
const LIFETIME := 30.0

var amount := 10
var _lifetime := LIFETIME


func initialize(value: int) -> void:
	amount = value


func _ready() -> void:
	add_to_group("money_pickups")
	collision_layer = 8
	collision_mask = 1
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)

	# Mesh visual: cilindro verde
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.2
	mesh.bottom_radius = 0.2
	mesh.height = 0.05
	mesh.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.7, 0.3, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.9, 0.3, 1.0)
	mat.emission_energy_multiplier = 1.5
	mesh.material = mat
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3(0, 0.1, 0)
	add_child(mesh_instance)

	# Rotación animada
	mesh_instance.rotation = Vector3(0, 0, 0)


func _process(delta: float) -> void:
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()
	# Rotar el mesh hijo
	if get_child_count() > 0:
		var mesh_child = get_child(0)
		if mesh_child is MeshInstance3D:
			mesh_child.rotate_y(delta * 2.0)


func _on_body_entered(body) -> void:
	if body.is_in_group("player") or body.name == "Player":
		GlobalSignals.emit_money_pickup(global_position, amount)
		SfxManager.play_money(global_position)
		queue_free()