extends Node3D
## Pool Party SFW en el muelle: piscina central, borde y escalones, seis
## camastros con sombrilla, barra, cabina de DJ y luces festivas sin sombras.
## Geometría estática compatible con RenderOpt; materiales en caché estática.

const CENTER := Vector3(312.0, 0.4, 0.0)
const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _mats := {}
var _anchor := CENTER
var _body: StaticBody3D = null
var _bar_anchor: Node3D = null
var _built := false


func setup(anchor: Vector3 = CENTER) -> void:
	_anchor = anchor


func _ready() -> void:
	add_to_group(&"pool_party_layout")
	position = _anchor
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_body = StaticBody3D.new()
	_body.name = "PoolPartyCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_pool()
	for i in 3:
		var z := -13.0 + float(i) * 13.0
		_lounger(-10.2, z, PI * 0.5)
		_lounger(10.2, z, -PI * 0.5)
	_bar()
	_dj_booth()
	_festive()


func _pool() -> void:
	var stone := PbrMaterials.concrete()
	var water := _mat("pool_water", Color(0.10, 0.55, 0.72), 0.35)
	_box(Vector3(11.6, 0.08, 19.6), Vector3(0.0, 0.02, 0.0), water)
	for z in [-10.15, 10.15]:
		_box(Vector3(12.8, 0.16, 0.7), Vector3(0.0, 0.08, z), stone)
		_solid(Vector3(12.8, 0.16, 0.7), Vector3(0.0, 0.08, z))
	for x in [-6.15, 6.15]:
		_box(Vector3(0.7, 0.16, 20.0), Vector3(x, 0.08, 0.0), stone)
		_solid(Vector3(0.7, 0.16, 20.0), Vector3(x, 0.08, 0.0))
	for i in 3:
		var step_y := 0.06 - float(i) * 0.08
		var step_z := 8.4 + float(i) * 0.45
		_box(Vector3(3.0, 0.12, 0.5), Vector3(0.0, step_y, step_z), stone)
		_solid(Vector3(3.0, 0.12, 0.5), Vector3(0.0, step_y, step_z))


func _lounger(x: float, z: float, yaw: float) -> void:
	var pivot := StaticBody3D.new()
	pivot.position = Vector3(x, 0.0, z)
	pivot.rotation.y = yaw
	pivot.collision_layer = 1
	pivot.collision_mask = 0
	add_child(pivot)
	var fabric := _mat("lounger", Color(0.95, 0.42, 0.50), 0.0, PbrMaterials.concrete())
	var metal := PbrMaterials.metal()
	_box(Vector3(0.8, 0.12, 2.0), Vector3(0.0, 0.38, 0.0), fabric, pivot)
	var back := _box(Vector3(0.8, 0.12, 0.9), Vector3(0.0, 0.62, -1.05), fabric, pivot)
	back.rotation.x = -0.55
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.06, 0.4, 0.06),
				Vector3(sx * 0.3, 0.2, sz * 0.8), metal, pivot)
	_solid_on(pivot, Vector3(0.9, 0.6, 2.1), Vector3(0.0, 0.3, 0.0))
	_cyl_on(pivot, 0.06, 2.3, Vector3(0.75, 1.15, 0.0), metal)
	_cyl_on(pivot, 1.35, 0.5, Vector3(0.75, 2.25, 0.0),
		_mat("umbrella", Color(0.96, 0.56, 0.22), 0.0, PbrMaterials.concrete()),
		12, 0.12)


func _bar() -> void:
	var wood := PbrMaterials.wood()
	var stone := PbrMaterials.concrete()
	_box(Vector3(6.0, 1.1, 1.2), Vector3(0.0, 0.55, 18.5), wood)
	_box(Vector3(6.4, 0.1, 1.4), Vector3(0.0, 1.15, 18.5), stone)
	_box(Vector3(6.0, 2.0, 0.35), Vector3(0.0, 1.0, 20.0), wood)
	_box(Vector3(6.8, 0.1, 3.4), Vector3(0.0, 2.7, 18.8), wood)
	for x in [-3.2, 3.2]:
		_box(Vector3(0.1, 2.7, 0.1), Vector3(x, 1.35, 18.8), PbrMaterials.metal())
	for x in [-1.8, 0.0, 1.8]:
		_cyl(0.24, 0.65, Vector3(x, 0.325, 17.3), PbrMaterials.metal(), 10)
	_solid(Vector3(6.0, 1.15, 1.4), Vector3(0.0, 0.575, 18.5))
	_solid(Vector3(6.0, 2.0, 0.35), Vector3(0.0, 1.0, 20.0))
	_bar_anchor = Node3D.new()
	_bar_anchor.name = "BarAnchor"
	_bar_anchor.position = Vector3(0.0, 0.0, 16.4)
	add_child(_bar_anchor)


func _dj_booth() -> void:
	var dark := _mat("booth_dark", Color(0.16, 0.18, 0.24), 0.0, PbrMaterials.metal())
	var neon := _mat("booth_neon", Color(0.95, 0.25, 0.75), 2.6)
	_box(Vector3(5.6, 0.2, 3.4), Vector3(0.0, 0.1, -18.4), PbrMaterials.concrete())
	_box(Vector3(5.6, 2.8, 0.2), Vector3(0.0, 1.4, -20.0), dark)
	_box(Vector3(6.0, 0.15, 3.8), Vector3(0.0, 2.9, -18.4), dark)
	_box(Vector3(3.2, 0.9, 0.7), Vector3(0.0, 1.1, -18.3), PbrMaterials.metal())
	_box(Vector3(2.4, 0.7, 0.06), Vector3(0.0, 2.1, -19.88), neon)
	for x in [-2.5, 2.5]:
		_box(Vector3(0.7, 1.9, 0.7), Vector3(x, 1.15, -18.5), dark)
	_solid(Vector3(5.6, 0.2, 3.4), Vector3(0.0, 0.1, -18.4))
	_solid(Vector3(5.6, 2.8, 0.2), Vector3(0.0, 1.4, -20.0))
	for x in [-2.5, 2.5]:
		_solid(Vector3(0.7, 1.9, 0.7), Vector3(x, 1.15, -18.5))


func _festive() -> void:
	var metal := PbrMaterials.metal()
	var bulb := _mat("bulb", Color(1.0, 0.82, 0.42), 3.0)
	var colors := [Color(1.0, 0.35, 0.65), Color(0.25, 0.85, 0.95), Color(1.0, 0.82, 0.42)]
	var index := 0
	for z in [-23.0, 0.0, 23.0]:
		for side in [-1.0, 1.0]:
			_box(Vector3(0.12, 4.2, 0.12), Vector3(side * 13.0, 2.1, z), metal)
		for i in 9:
			var t := float(i) / 8.0
			var x := -13.0 + 26.0 * t
			var y := 4.05 - sin(t * PI) * 0.35
			_box(Vector3(0.14, 0.14, 0.14), Vector3(x, y, z), bulb)
		_light(Vector3(0.0, 4.0, z), colors[index % colors.size()])
		index += 1


func _light(at: Vector3, color: Color) -> void:
	var light := OmniLight3D.new()
	light.name = "PartyLight"
	light.position = at
	light.light_color = color
	light.light_energy = 2.2
	light.omni_range = 18.0
	light.shadow_enabled = false
	add_child(light)


func _box(size: Vector3, pos: Vector3, material: Material,
		parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = SHADOW_OFF
	var host: Node3D = self if parent == null else parent
	host.add_child(instance)
	return instance


func _cyl(radius: float, height: float, pos: Vector3, material: Material,
		segments := 16, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = SHADOW_OFF
	add_child(instance)
	return instance


func _cyl_on(parent: Node3D, radius: float, height: float, pos: Vector3,
		material: Material, segments := 16, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = SHADOW_OFF
	parent.add_child(instance)
	return instance


func _solid(size: Vector3, pos: Vector3) -> void:
	_solid_on(_body, size, pos)


func _solid_on(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = pos
	body.add_child(collision)


static func _mat(key: String, color: Color, energy := 0.0,
		base: StandardMaterial3D = null) -> StandardMaterial3D:
	if not _mats.has(key):
		var material: StandardMaterial3D = base.duplicate() if base != null \
			else StandardMaterial3D.new()
		material.albedo_color = color
		if energy > 0.0:
			material.roughness = 0.35
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = energy
		_mats[key] = material
	return _mats[key]


func bar_anchor() -> Node3D:
	return _bar_anchor
