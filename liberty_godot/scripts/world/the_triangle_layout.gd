extends Node3D
## Decorado interior de The Triangle en cuatro zonas: acceso (cordones,
## guardarropa y rótulo), barra (estante con botellas y vasos en MultiMesh,
## taburetes), pista con cabina de DJ y zona de privados. Materiales y mallas
## compartidos, sin sombras y con solo dos luces propias (shadow_enabled = false).
## Es estático: dormido solo se oculta.

const ZONES: Array[String] = ["Access", "Bar", "DanceFloor", "Privates"]
const BOTTLE_ROWS: Array[float] = [1.02, 1.72, 2.42]
const BOTTLES_PER_ROW := 16
const GLASSES := 12
const BOTTLE_TINTS: Array[Color] = [
	Color(0.15, 0.45, 0.2), Color(0.55, 0.3, 0.08), Color(0.75, 0.75, 0.82),
	Color(0.45, 0.06, 0.12), Color(0.12, 0.25, 0.55),
]

static var _shared := {}

var _zones := {}
var _lights: Array[Light3D] = []
var _bottles: MultiMeshInstance3D = null
var _glasses: MultiMeshInstance3D = null


func build() -> void:
	name = "TheTriangleLayout"
	for zone_name in ZONES:
		var zone := Node3D.new()
		zone.name = zone_name
		add_child(zone)
		_zones[zone_name] = zone
	_build_access(_zones["Access"])
	_build_bar(_zones["Bar"])
	_build_dance(_zones["DanceFloor"])
	_build_privates(_zones["Privates"])


## Acceso: alfombra, pasillo de cordones, guardarropa y rótulo de la casa.
func _build_access(zone: Node3D) -> void:
	_box(zone, "EntryCarpet", Vector3(2.6, 0.02, 4.4), Vector3(0.0, 0.01, 12.4), _mat("velvet"))
	for z in [9.0, 10.6]:
		for side in [-1.0, 1.0]:
			_post(zone, Vector3(side * 1.25, 0.0, z))
	for side in [-1.0, 1.0]:
		_box(zone, "", Vector3(0.012, 0.012, 1.6), Vector3(side * 1.25, 0.9, 9.8), _mat("velvet"))
	_solid(zone, "CoatCheck", Vector3(3.0, 1.1, 0.8), Vector3(-6.0, 0.55, 12.9), _mat("wood"))
	_box(zone, "", Vector3(3.0, 0.05, 0.85), Vector3(-6.0, 1.12, 12.9), _mat("gold"))
	_sign(zone, "THE TRIANGLE", Vector3(0.0, 4.6, 14.6), Color(1.0, 0.25, 0.6), 110, PI)
	_box(zone, "", Vector3(7.0, 0.1, 0.06), Vector3(0.0, 3.95, 14.7), _mat("neon_pink"))


## Barra: estante trasero, botellas y vasos instanciados, taburetes y luz ámbar.
func _build_bar(zone: Node3D) -> void:
	_solid(zone, "BackShelf", Vector3(8.0, 3.0, 0.6), Vector3(-12.0, 1.5, -11.9), _mat("wood"))
	for y in BOTTLE_ROWS:
		_box(zone, "", Vector3(7.6, 0.04, 0.42), Vector3(-12.0, y - 0.02, -11.45), _mat("neon_amber"))
	_box(zone, "", Vector3(8.0, 0.05, 1.6), Vector3(-12.0, 1.125, -8.0), _mat("gold"))
	var bottle := CylinderMesh.new()
	bottle.top_radius = 0.025
	bottle.bottom_radius = 0.05
	bottle.height = 0.3
	bottle.radial_segments = 8
	bottle.rings = 1
	bottle.material = _mat("glass")
	var spots := PackedVector3Array()
	for y in BOTTLE_ROWS:
		for i in BOTTLES_PER_ROW:
			spots.append(Vector3(-15.5 + i * 0.47, y + 0.15, -11.45))
	_bottles = _instanced(zone, "Bottles", bottle, spots, true)
	var glass := CylinderMesh.new()
	glass.top_radius = 0.045
	glass.bottom_radius = 0.035
	glass.height = 0.12
	glass.radial_segments = 8
	glass.rings = 1
	glass.material = _mat("glass")
	spots = PackedVector3Array()
	for i in GLASSES:
		spots.append(Vector3(-15.3 + i * 0.58, 1.21, -7.55 + 0.1 * float(i % 2)))
	_glasses = _instanced(zone, "Glasses", glass, spots, false)
	var stool := CylinderMesh.new()
	stool.top_radius = 0.22
	stool.bottom_radius = 0.12
	stool.height = 0.76
	stool.radial_segments = 10
	stool.material = _mat("chrome")
	spots = PackedVector3Array([Vector3(-15.4, 0.38, -6.7), Vector3(-12.9, 0.38, -6.7),
		Vector3(-10.5, 0.38, -6.7), Vector3(-8.6, 0.38, -6.7)])
	_instanced(zone, "Stools", stool, spots, false)
	_light(zone, Vector3(-12.0, 2.7, -10.2), Color(1.0, 0.62, 0.25), 7.0)


## Pista: baldosas de luz instanciadas y cabina de DJ con platos y altavoces.
func _build_dance(zone: Node3D) -> void:
	var tile := BoxMesh.new()
	tile.size = Vector3(1.85, 0.012, 1.85)
	tile.material = _mat("tile")
	var spots := PackedVector3Array()
	for x in 8:
		for z in 5:
			spots.append(Vector3(-7.0 + x * 2.0, 0.062, -2.0 + z * 2.0))
	_instanced(zone, "FloorTiles", tile, spots, true)
	_solid(zone, "DJRiser", Vector3(3.0, 0.45, 4.4), Vector3(-10.6, 0.225, 3.0), _mat("metal"))
	_solid(zone, "DJDesk", Vector3(0.9, 1.0, 2.8), Vector3(-9.6, 0.95, 3.0), _mat("metal"))
	_box(zone, "", Vector3(0.06, 0.08, 2.8), Vector3(-9.13, 1.0, 3.0), _mat("neon_cyan"))
	for z in [2.35, 3.65]:
		var deck := MeshInstance3D.new()
		var platter := CylinderMesh.new()
		platter.top_radius = 0.2
		platter.bottom_radius = 0.2
		platter.height = 0.04
		platter.material = _mat("chrome")
		deck.mesh = platter
		deck.position = Vector3(-9.6, 1.47, z)
		_quiet(deck)
		zone.add_child(deck)
	_box(zone, "Mixer", Vector3(0.4, 0.06, 0.5), Vector3(-9.6, 1.48, 3.0), _mat("neon_cyan"))
	for z in [0.4, 5.6]:
		_solid(zone, "Speaker", Vector3(0.9, 2.2, 0.9), Vector3(-10.8, 1.1, z), _mat("metal"))
		_box(zone, "", Vector3(0.04, 1.6, 0.6), Vector3(-10.33, 1.2, z), _mat("neon_pink"))
	_sign(zone, "DJ", Vector3(-9.5, 2.3, 3.0), Color(0.3, 1.0, 0.95), 96, -PI * 0.5)
	_light(zone, Vector3(-9.4, 3.2, 3.0), Color(0.3, 0.9, 1.0), 6.5)


## Privados: cordón con paso central, mesas de cóctel y rótulo.
func _build_privates(zone: Node3D) -> void:
	for x in [8.4, 11.0, 13.0, 15.6]:
		_post(zone, Vector3(x, 0.3, -4.8))
	for x in [9.7, 14.3]:
		_box(zone, "", Vector3(2.6, 0.012, 0.012), Vector3(x, 1.2, -4.8), _mat("velvet"))
	for x in [9.6, 14.4]:
		_box(zone, "CocktailTable", Vector3(0.7, 0.05, 0.7), Vector3(x, 0.85, -7.0), _mat("gold"))
		_box(zone, "", Vector3(0.08, 0.55, 0.08), Vector3(x, 0.575, -7.0), _mat("chrome"))
	_sign(zone, "PRIVADOS", Vector3(12.0, 3.7, -11.0), Color(1.0, 0.3, 0.75), 72, 0.0)


func _post(zone: Node3D, base: Vector3) -> void:
	var post := MeshInstance3D.new()
	if not _shared.has("post"):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.035
		mesh.bottom_radius = 0.05
		mesh.height = 0.95
		mesh.radial_segments = 8
		mesh.material = _mat("gold")
		_shared["post"] = mesh
	post.mesh = _shared["post"]
	post.position = base + Vector3(0.0, 0.475, 0.0)
	_quiet(post)
	zone.add_child(post)


func _box(zone: Node3D, box_name: String, size: Vector3, at: Vector3,
		material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	if not box_name.is_empty():
		mesh.name = box_name
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	mesh.position = at
	_quiet(mesh)
	zone.add_child(mesh)
	return mesh


func _solid(zone: Node3D, body_name: String, size: Vector3, at: Vector3,
		material: Material) -> void:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = at
	zone.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	_box(body, "", size, Vector3.ZERO, material)


## Un único draw call para todas las copias; color por instancia opcional.
func _instanced(zone: Node3D, node_name: String, mesh: Mesh, spots: PackedVector3Array,
		tinted: bool) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = tinted
	multi.mesh = mesh
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
		if tinted:
			multi.set_instance_color(i, BOTTLE_TINTS[(i * 7 + i / 5) % BOTTLE_TINTS.size()])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multi
	_quiet(instance)
	zone.add_child(instance)
	return instance


func _sign(zone: Node3D, text: String, at: Vector3, color: Color, size: int, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.05, 0.0, 0.03, 1.0)
	label.position = at
	label.rotation.y = yaw
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(label)


func _light(zone: Node3D, at: Vector3, color: Color, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.4
	light.omni_range = reach
	light.shadow_enabled = false
	light.position = at
	zone.add_child(light)
	_lights.append(light)


func _quiet(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Materiales compartidos por todo el club, creados una sola vez.
static func _mat(key: String) -> Material:
	if _shared.has(key):
		return _shared[key]
	var material := StandardMaterial3D.new()
	match key:
		"wood": material = PbrMaterials.wood()
		"metal": material = PbrMaterials.metal()
		"velvet": material.albedo_color = Color(0.42, 0.03, 0.08); material.roughness = 0.9
		"gold": material.albedo_color = Color(0.72, 0.55, 0.16); material.metallic = 0.9; material.roughness = 0.25
		"chrome": material.albedo_color = Color(0.8, 0.8, 0.86); material.metallic = 0.95; material.roughness = 0.12
		"glass":
			material.vertex_color_use_as_albedo = true
			material.albedo_color = Color(0.9, 0.95, 1.0)
			material.roughness = 0.08
			material.metallic = 0.35
		"tile":
			material.vertex_color_use_as_albedo = true
			material.emission_enabled = true
			material.emission = Color(0.55, 0.2, 0.85)
			material.emission_energy_multiplier = 0.9
		_:
			var neon := {"neon_pink": Color(1.0, 0.15, 0.6), "neon_cyan": Color(0.2, 0.95, 1.0),
				"neon_amber": Color(1.0, 0.6, 0.2)}
			var color: Color = neon.get(key, Color.WHITE)
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = color
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = 3.0
	_shared[key] = material
	return material


func set_awake(awake: bool) -> void:
	visible = awake


func zone(zone_name: String) -> Node3D:
	return _zones.get(zone_name)


func bottle_count() -> int:
	return _bottles.multimesh.instance_count if _bottles != null else 0


func glass_count() -> int:
	return _glasses.multimesh.instance_count if _glasses != null else 0


func lights() -> Array[Light3D]:
	return _lights
