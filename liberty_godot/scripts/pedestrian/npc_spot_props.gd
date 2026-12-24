extends RefCounted
## Utilería de los figurantes: el motor en su soporte que revisa el mecánico y el
## taco de quien come en un puesto. Una sola malla por objeto, compartida.

const STEEL := Color(0.2, 0.21, 0.23)
const PAINT := Color(0.55, 0.12, 0.08)
const RUBBER := Color(0.05, 0.05, 0.055)
const CORN := Color(0.86, 0.68, 0.34)
const FILLING := Color(0.3, 0.36, 0.14)
const ENGINE_SIZE := Vector3(0.66, 1.0, 0.72)
## [medida, centro, tono, ¿cilindro?]. El cilindro lleva (radio, alto, 0).
const ENGINE_PARTS := [
	[Vector3(0.08, 0.08, 0.72), Vector3(-0.28, 0.04, 0), STEEL, false],
	[Vector3(0.08, 0.08, 0.72), Vector3(0.28, 0.04, 0), STEEL, false],
	[Vector3(0.08, 0.5, 0.08), Vector3(-0.28, 0.3, 0), STEEL, false],
	[Vector3(0.08, 0.5, 0.08), Vector3(0.28, 0.3, 0), STEEL, false],
	[Vector3(0.5, 0.36, 0.6), Vector3(0, 0.68, 0), STEEL, false],
	[Vector3(0.34, 0.14, 0.42), Vector3(0, 0.44, 0), RUBBER, false],
	[Vector3(0.17, 0.12, 0.56), Vector3(-0.15, 0.92, 0), PAINT, false],
	[Vector3(0.17, 0.12, 0.56), Vector3(0.15, 0.92, 0), PAINT, false],
	[Vector3(0.12, 0.08, 0), Vector3(0, 0.96, 0.05), RUBBER, true],
]
const TACO_PARTS := [
	[Vector3(0.075, 0.016, 0), Vector3(0, 0.014, 0), CORN, true],
	[Vector3(0.068, 0.014, 0), Vector3.ZERO, FILLING, true],
	[Vector3(0.075, 0.016, 0), Vector3(0, -0.014, 0), CORN, true],
]
## La palma, desde el hueso de la mano.
const PALM := Vector3(0.0, 0.1, 0.03)

static var _meshes := {}  # nombre -> ArrayMesh


## Motor en su soporte, con colisión y apagado hasta que un punto lo use.
static func engine() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "EngineStand"
	body.collision_mask = 0
	body.add_child(_mesh_node(&"engine", ENGINE_PARTS))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = ENGINE_SIZE
	shape.shape = box
	shape.position.y = ENGINE_SIZE.y * 0.5
	body.add_child(shape)
	return body


## Taco en la mano izquierda, la que el clip lleva a la altura de la boca, oculto
## hasta que coma.
static func taco(model: Node3D) -> Node3D:
	var hand := BoneAttachment3D.new()
	hand.name = "Meal"
	hand.bone_name = "hand_l"
	hand.visible = false
	var mesh := _mesh_node(&"taco", TACO_PARTS)
	mesh.position = PALM
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(mesh)
	model.find_child("Skeleton3D", true, false).add_child(hand)
	return hand


static func _mesh_node(key: StringName, parts: Array) -> MeshInstance3D:
	if not _meshes.has(key):
		_meshes[key] = _merge(parts)
	var node := MeshInstance3D.new()
	node.mesh = _meshes[key]
	return node


## Funde las piezas en una malla con una superficie por tono.
static func _merge(parts: Array) -> ArrayMesh:
	var tools := {}
	for part: Array in parts:
		var tone: Color = part[2]
		if not tools.has(tone):
			tools[tone] = SurfaceTool.new()
		tools[tone].append_from(_primitive(part[0], part[3]), 0,
			Transform3D(Basis.IDENTITY, part[1]))
	var mesh := ArrayMesh.new()
	for tone: Color in tools:
		var material := StandardMaterial3D.new()
		material.albedo_color = tone
		material.roughness = 0.6
		tools[tone].set_material(material)
		tools[tone].commit(mesh)
	return mesh


static func _primitive(size: Vector3, round_part: bool) -> PrimitiveMesh:
	if not round_part:
		var box := BoxMesh.new()
		box.size = size
		return box
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = size.x
	cylinder.bottom_radius = size.x
	cylinder.height = size.y
	cylinder.radial_segments = 14
	cylinder.rings = 0
	return cylinder
