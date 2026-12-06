extends Node3D
## Humanoide estilizado compuesto (cabeza, torso, brazos y piernas
## articulados) construido en código. El rol define ropa y accesorios:
## "player", "civil" u "officer".

@export var role := "civil"

const SKIN := Color(0.82, 0.66, 0.52)
const HAIR := Color(0.12, 0.08, 0.06)

var _left_arm: Node3D = null
var _right_arm: Node3D = null
var _left_leg: Node3D = null
var _right_leg: Node3D = null
var _torso_material: StandardMaterial3D = null
var _phase := 0.0


func _ready() -> void:
	_build()


func get_body_material() -> Material:
	return _torso_material


func _build() -> void:
	var palette := _palette()
	var skin := _material(SKIN, 0.8)
	_torso_material = _material(palette[0], 0.75)
	var pants := _material(palette[1], 0.85)
	var hair := _material(HAIR, 0.9)

	_box(self, Vector3(0.34, 0.18, 0.22), Vector3(0, -0.02, 0), pants)
	_box(self, Vector3(0.46, 0.56, 0.26), Vector3(0, 0.32, 0), _torso_material)

	var head := _sphere(self, 0.135, Vector3(0, 0.72, 0), skin)
	head.scale = Vector3(1.0, 1.1, 0.95)
	_box(self, Vector3(0.27, 0.09, 0.26), Vector3(0, 0.83, 0.01), hair)

	_left_arm = _limb(Vector3(-0.3, 0.52, 0), Vector3(0.12, 0.52, 0.14),
		Vector3(0, -0.26, 0), _torso_material, skin)
	_right_arm = _limb(Vector3(0.3, 0.52, 0), Vector3(0.12, 0.52, 0.14),
		Vector3(0, -0.26, 0), _torso_material, skin)
	_left_leg = _limb(Vector3(-0.11, -0.1, 0), Vector3(0.16, 0.8, 0.18),
		Vector3(0, -0.4, 0), pants, _material(Color(0.06, 0.05, 0.05), 0.9))
	_right_leg = _limb(Vector3(0.11, -0.1, 0), Vector3(0.16, 0.8, 0.18),
		Vector3(0, -0.4, 0), pants, _material(Color(0.06, 0.05, 0.05), 0.9))

	if role == "officer":
		_build_officer_accessories()
	elif role == "player":
		_build_player_accessories()


func _build_officer_accessories() -> void:
	var navy := _material(Color(0.07, 0.09, 0.2), 0.6, 0.1)
	_box(self, Vector3(0.3, 0.09, 0.3), Vector3(0, 0.9, 0), navy)
	_box(self, Vector3(0.32, 0.03, 0.12), Vector3(0, 0.87, -0.16), navy)
	var badge := _material(Color(0.9, 0.75, 0.2), 0.35, 0.6,
		Color(1.0, 0.8, 0.3), 0.6)
	_box(self, Vector3(0.06, 0.08, 0.02), Vector3(0.12, 0.42, -0.14), badge)
	var belt := _material(Color(0.04, 0.04, 0.05), 0.8, 0.1)
	_box(self, Vector3(0.4, 0.06, 0.24), Vector3(0, 0.02, 0), belt)


func _build_player_accessories() -> void:
	var jacket := _material(Color(0.1, 0.13, 0.2), 0.6, 0.15)
	_box(self, Vector3(0.48, 0.22, 0.28), Vector3(0, 0.14, 0), jacket)
	var badge := _material(Color(0.7, 0.72, 0.78), 0.4, 0.5)
	_box(self, Vector3(0.5, 0.03, 0.03), Vector3(0, 0.58, -0.13), badge)


func _limb(pivot: Vector3, size: Vector3, offset: Vector3, upper: Material,
		lower: Material) -> Node3D:
	var root := Node3D.new()
	root.position = pivot
	add_child(root)
	_box(root, size, offset, upper)
	_box(root, size * Vector3(1.15, 0.28, 1.15), offset + Vector3(0, -size.y * 0.5, 0), lower)
	return root


func _palette() -> Array:
	match role:
		"player":
			return [Color(0.56, 0.22, 0.2), Color(0.1, 0.12, 0.2)]
		"officer":
			return [Color(0.1, 0.14, 0.34), Color(0.07, 0.09, 0.2)]
	var variants := [
		[Color(0.62, 0.28, 0.22), Color(0.14, 0.15, 0.19)],
		[Color(0.24, 0.42, 0.55), Color(0.1, 0.11, 0.14)],
		[Color(0.55, 0.48, 0.25), Color(0.16, 0.14, 0.12)],
		[Color(0.35, 0.24, 0.5), Color(0.09, 0.09, 0.12)],
		[Color(0.75, 0.72, 0.68), Color(0.18, 0.2, 0.24)],
	]
	return variants[get_instance_id() % variants.size()]


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)
	return instance


func _sphere(parent: Node3D, radius: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)
	return instance


func _material(color: Color, roughness: float, metallic: float = 0.0,
		emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = energy
	return mat


func _process(delta: float) -> void:
	if _left_leg == null:
		return
	var speed := 0.0
	var body := get_parent()
	if body is CharacterBody3D:
		var velocity: Vector3 = (body as CharacterBody3D).velocity
		speed = Vector2(velocity.x, velocity.z).length()
	var swing := clampf(speed / 7.0, 0.0, 1.0) * 0.65
	_phase += delta * (2.5 + speed * 1.5)
	var s := sin(_phase) * swing
	_left_arm.rotation.x = s
	_right_arm.rotation.x = -s
	_left_leg.rotation.x = -s
	_right_leg.rotation.x = s
