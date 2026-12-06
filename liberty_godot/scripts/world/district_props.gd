extends RefCounted
## Mobiliario físico del distrito: farolas, barriles, contenedores y buzones
## repartidos por las aceras como cuerpos rígidos.

const COLS := 4
const ROWS := 3
const PITCH := 50.0
const SIDEWALK_HEIGHT := 0.18

const OFFSETS: Array[Vector3] = [
	Vector3(-15.0, 0.0, -15.0), Vector3(15.0, 0.0, -15.0),
	Vector3(15.0, 0.0, 15.0), Vector3(-15.0, 0.0, 15.0),
	Vector3(0.0, 0.0, -15.5),
]


static func build(parent: Node3D, concrete: StandardMaterial3D) -> void:
	for col in COLS:
		for row in ROWS:
			var center := Vector3(-75.0 + float(col) * PITCH, 0.0,
				-50.0 + float(row) * PITCH)
			for k in OFFSETS.size():
				var kind := (col * ROWS + row + k) % 4
				_add_prop(parent, kind,
					center + OFFSETS[k] + Vector3(0.0, SIDEWALK_HEIGHT, 0.0),
					"%d_%d_%d" % [col, row, k], concrete)


static func _add_prop(parent: Node3D, kind: int, position3: Vector3, tag: String,
		concrete: StandardMaterial3D) -> void:
	match kind:
		0:
			_cylinder_prop(parent, position3, 0.16, 5.0, 140.0, concrete, tag)
		1:
			var red := _material(Color(0.55, 0.12, 0.10), 0.6, 0.2)
			_cylinder_prop(parent, position3, 0.22, 0.75, 45.0, red, tag)
		2:
			var metal := _material(Color(0.20, 0.22, 0.20), 0.5, 0.6)
			_cylinder_prop(parent, position3, 0.32, 0.9, 20.0, metal, tag)
		_:
			var yellow := _material(Color(0.75, 0.55, 0.10), 0.7, 0.1)
			_box_prop(parent, position3, Vector3(1.8, 0.9, 0.35), 70.0, yellow, tag)


static func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


static func _cylinder_prop(parent: Node3D, position3: Vector3, radius: float,
		height: float, mass: float, material: StandardMaterial3D, tag: String) -> void:
	var body := RigidBody3D.new()
	body.name = "PropCylinder_" + tag
	body.mass = mass
	body.position = position3 + Vector3(0.0, height * 0.5, 0.0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	body.add_child(collision)
	body.linear_damp = 0.2
	body.angular_damp = 0.5
	parent.add_child(body)


static func _box_prop(parent: Node3D, position3: Vector3, size: Vector3, mass: float,
		material: StandardMaterial3D, tag: String) -> void:
	var body := RigidBody3D.new()
	body.name = "PropBox_" + tag
	body.mass = mass
	body.position = position3 + Vector3(0.0, size.y * 0.5, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.linear_damp = 0.2
	body.angular_damp = 0.5
	parent.add_child(body)
