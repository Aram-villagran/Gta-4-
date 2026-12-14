extends RefCounted
## Mobiliario urbano ligero sobre las aceras del centro: hidrantes, parquímetros,
## buzones y botes de basura. Usa ocho esquinas de las manzanas centrales de la
## fila 1 del núcleo, a 1,8 m del bordillo: quedan fuera de la huella de los
## edificios, lejos de las plazas y de las seis paradas de transit_shelters.gd.
## Recursos compartidos en static var; sin colisiones y sin trabajo por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TransitShelters := preload("res://scripts/world/transit_shelters.gd")

## Calles cada 50 m con 14 m de calzada: el borde de la manzana de 36 m es el
## bordillo. El mobiliario se retranquea 2,0 m (mínimo pedido: 1,5 m); con el
## ancho del buzón (0,34 m) quedan 1,66 m libres hasta la calzada.
const CORNER_INSET := 2.0
const PLAZA_CLEAR := 18.0
const STOP_CLEAR := 10.0
const PLAZAS: Array[Vector3] = [
	Vector3(-31.0, 0.0, -42.0),
	Vector3(19.0, 0.0, 58.0),
	Vector3(83.5, 0.0, -56.5),
]
## [col, row, signo_x, signo_z] de las ocho esquinas seguras del centro.
const CENTER_CORNERS: Array[Vector4i] = [
	Vector4i(0, 1, -1, -1), Vector4i(0, 1, -1, 1),
	Vector4i(1, 1, 1, -1), Vector4i(1, 1, 1, 1),
	Vector4i(2, 1, -1, -1), Vector4i(2, 1, -1, 1),
	Vector4i(3, 1, 1, -1), Vector4i(3, 1, 1, 1),
]

static var _box: BoxMesh = null
static var _cyl: CylinderMesh = null
static var _red: StandardMaterial3D = null
static var _blue: StandardMaterial3D = null
static var _metal: StandardMaterial3D = null
static var _dark: StandardMaterial3D = null
static var _screen: StandardMaterial3D = null


static func build(parent: Node3D) -> void:
	if parent == null or parent.get_node_or_null(^"StreetProps") != null:
		return
	_ensure_resources()
	var root := Node3D.new()
	root.name = "StreetProps"
	root.add_to_group(&"street_props")
	parent.add_child(root)
	var index := 0
	for spec in CENTER_CORNERS:
		var position3 := _corner(spec)
		if not _is_safe(position3):
			continue
		_add_prop(root, index, position3, PI * 0.5 * float(spec.z))
		index += 1


static func _corner(spec: Vector4i) -> Vector3:
	var offset := CityConfig.BLOCK_SIZE * 0.5 - CORNER_INSET
	var center := CityConfig.block_center(spec.x, spec.y)
	return center + Vector3(float(spec.z) * offset, CityConfig.SIDEWALK_HEIGHT,
		float(spec.w) * offset)


## Comprueba el ancla contra las plazas y las paradas antes de colocar nada.
static func _is_safe(position3: Vector3) -> bool:
	var flat := Vector2(position3.x, position3.z)
	for plaza in PLAZAS:
		if flat.distance_to(Vector2(plaza.x, plaza.z)) < PLAZA_CLEAR:
			return false
	for stop in TransitShelters.anchors():
		if flat.distance_to(Vector2(stop.x, stop.z)) < STOP_CLEAR:
			return false
	return true


static func _add_prop(root: Node3D, index: int, position3: Vector3,
		yaw: float) -> void:
	var node := Node3D.new()
	node.name = "StreetProp_%02d" % (index + 1)
	node.position = position3
	node.rotation.y = yaw
	root.add_child(node)
	match index % 4:
		0:
			_hydrant(node)
		1:
			_parking_meter(node)
		2:
			_mailbox(node)
		_:
			_trash_can(node)


static func _hydrant(root: Node3D) -> void:
	_part(root, _cyl, _dark, Vector3(0.0, 0.05, 0.0),
		Vector3(0.38, 0.10, 0.38))
	_part(root, _cyl, _red, Vector3(0.0, 0.38, 0.0),
		Vector3(0.28, 0.56, 0.28))
	_part(root, _cyl, _red, Vector3(0.0, 0.69, 0.0),
		Vector3(0.20, 0.12, 0.20))
	_part(root, _cyl, _red, Vector3(0.0, 0.78, 0.0),
		Vector3(0.08, 0.08, 0.08))
	for side in [-1.0, 1.0]:
		_part(root, _cyl, _red, Vector3(side * 0.20, 0.45, 0.0),
			Vector3(0.10, 0.22, 0.10), Vector3(0.0, 0.0, PI * 0.5))


static func _parking_meter(root: Node3D) -> void:
	_part(root, _cyl, _dark, Vector3(0.0, 0.04, 0.0),
		Vector3(0.20, 0.08, 0.20))
	_part(root, _cyl, _metal, Vector3(0.0, 0.63, 0.0),
		Vector3(0.08, 1.18, 0.08))
	_part(root, _box, _dark, Vector3(0.0, 1.36, 0.0),
		Vector3(0.26, 0.44, 0.18))
	_part(root, _box, _screen, Vector3(0.0, 1.42, 0.10),
		Vector3(0.16, 0.12, 0.02))
	_part(root, _box, _metal, Vector3(0.0, 1.20, 0.10),
		Vector3(0.10, 0.02, 0.02))


static func _mailbox(root: Node3D) -> void:
	for x in [-0.22, 0.22]:
		_part(root, _box, _dark, Vector3(x, 0.30, 0.0),
			Vector3(0.08, 0.60, 0.08))
	_part(root, _box, _blue, Vector3(0.0, 0.86, 0.0),
		Vector3(0.68, 0.58, 0.46))
	_part(root, _box, _blue, Vector3(0.0, 1.18, 0.0),
		Vector3(0.68, 0.10, 0.46))
	_part(root, _box, _dark, Vector3(0.0, 1.02, 0.24),
		Vector3(0.44, 0.05, 0.02))


static func _trash_can(root: Node3D) -> void:
	_part(root, _cyl, _metal, Vector3(0.0, 0.38, 0.0),
		Vector3(0.50, 0.76, 0.50))
	_part(root, _cyl, _dark, Vector3(0.0, 0.78, 0.0),
		Vector3(0.56, 0.06, 0.56))
	_part(root, _cyl, _metal, Vector3(0.0, 0.87, 0.0),
		Vector3(0.54, 0.10, 0.54))
	for side in [-1.0, 1.0]:
		_part(root, _box, _metal, Vector3(0.0, 0.55, side * 0.24),
			Vector3(0.06, 0.30, 0.03))


static func _part(parent: Node3D, mesh: Mesh, material: Material,
		position3: Vector3, size3: Vector3,
		rotation3 := Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position3
	instance.rotation = rotation3
	instance.scale = size3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _ensure_resources() -> void:
	if _box != null:
		return
	_box = BoxMesh.new()
	_box.size = Vector3.ONE
	_cyl = CylinderMesh.new()
	_cyl.top_radius = 0.5
	_cyl.bottom_radius = 0.5
	_cyl.height = 1.0
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_red = _mat(Color(0.72, 0.12, 0.10), 0.55, 0.15)
	_blue = _mat(Color(0.10, 0.24, 0.52), 0.45, 0.35)
	_metal = _mat(Color(0.24, 0.27, 0.30), 0.35, 0.70)
	_dark = _mat(Color(0.09, 0.10, 0.12), 0.50, 0.55)
	_screen = _mat(Color(0.10, 0.42, 0.28), 0.30, 0.10)
	_screen.emission_enabled = true
	_screen.emission = Color(0.22, 0.95, 0.55)
	_screen.emission_energy_multiplier = 1.6


static func _mat(color: Color, roughness: float,
		metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
