extends Node3D
## Plaza de la fuente en el bloque (2,2) SO (x 12..26, z 52..64): fuente de dos
## tazas, cuatro bancas, tres luminarias sin sombras y tres peatones del rig.
## Duerme a más de 80 m: invisible y sin procesar.

const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")
const CENTER := Vector3(19.0, 0.18, 58.0)
const SLEEP_SQR := 80.0 * 80.0
const CHECK_PERIOD := 0.25
const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _mats := {}
var _npcs: Array[Node3D] = []
var _anchor := CENTER
var _player: Node3D = null
var _body: StaticBody3D = null
var _awake := true
var _tick := 0.0
var _built := false


func setup(anchor: Vector3 = CENTER) -> void:
	_anchor = anchor


func _ready() -> void:
	add_to_group(&"urban_fountain_plaza")
	position = _anchor
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_body = StaticBody3D.new()
	_body.name = "FountainCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_fountain()
	_bench(-4.4, 1.2, PI * 0.5)
	_bench(4.4, 1.2, -PI * 0.5)
	_bench(-3.0, 4.2, 0.0)
	_bench(3.0, 4.2, PI)
	_lamp(-6.2, -5.0)
	_lamp(6.2, -5.0)
	_lamp(0.0, 5.3)
	_npc(Vector3(-3.6, 0.0, 2.8), 2.5, 7201)
	_npc(Vector3(3.4, 0.0, 2.6), -2.4, 7202)
	_npc(Vector3(0.4, 0.0, -3.5), 0.2, 7203)


func _fountain() -> void:
	var stone := PbrMaterials.concrete()
	var water := _tint("water", PbrMaterials.concrete(), Color(0.18, 0.45, 0.62))
	_cyl(2.45, 0.7, Vector3(0.0, 0.35, 0.0), stone, 20)
	_cyl(2.05, 0.08, Vector3(0.0, 0.72, 0.0), water, 20)
	_cyl(0.42, 1.5, Vector3(0.0, 0.75, 0.0), stone, 12)
	_cyl(1.05, 0.16, Vector3(0.0, 1.55, 0.0), stone, 16)
	_cyl(0.95, 0.06, Vector3(0.0, 1.64, 0.0), water, 16)
	_cyl(0.12, 0.7, Vector3(0.0, 1.95, 0.0), stone, 8)
	var shape := CylinderShape3D.new()
	shape.radius = 2.5
	shape.height = 0.75
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.375, 0.0)
	_body.add_child(collision)


func _bench(x: float, z: float, yaw: float) -> void:
	var bench := StaticBody3D.new()
	bench.position = Vector3(x, 0.0, z)
	bench.rotation.y = yaw
	bench.collision_layer = 1
	bench.collision_mask = 0
	add_child(bench)
	var wood := PbrMaterials.wood()
	_box(Vector3(1.9, 0.12, 0.55), Vector3(0.0, 0.55, 0.0), wood, bench)
	_box(Vector3(1.9, 0.55, 0.1), Vector3(0.0, 0.86, -0.23), wood, bench)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.12, 0.55, 0.5), Vector3(sx * 0.78, 0.275, 0.0),
			PbrMaterials.metal(), bench)
	_solid_on(bench, Vector3(1.9, 0.9, 0.6), Vector3(0.0, 0.45, 0.0))


func _lamp(x: float, z: float) -> void:
	var pos := Vector3(x, 0.0, z)
	_box(Vector3(0.12, 3.1, 0.12), pos + Vector3(0.0, 1.55, 0.0), PbrMaterials.metal())
	_box(Vector3(0.46, 0.16, 0.46), pos + Vector3(0.0, 3.14, 0.0),
		_glow("lamp", Color(1.0, 0.88, 0.62), 2.0))
	var light := OmniLight3D.new()
	light.name = "PlazaLight"
	light.position = pos + Vector3(0.0, 2.95, 0.0)
	light.light_color = Color(1.0, 0.86, 0.62)
	light.light_energy = 1.5
	light.omni_range = 8.0
	light.shadow_enabled = false
	add_child(light)


func _npc(pos: Vector3, yaw: float, seed_id: int) -> void:
	var npc := Node3D.new()
	npc.name = "AmbientNpc%d" % (_npcs.size() + 1)
	npc.position = pos
	npc.rotation.y = yaw
	npc.set_meta(&"npc_seed", seed_id)
	npc.add_to_group(&"pedestrians")
	var visual: Node3D = RigVisual.new()
	visual.name = "Visual"
	npc.add_child(visual)
	add_child(npc)
	npc.remove_from_group(&"pedestrians")
	NpcAppearance.apply(npc)
	_npcs.append(npc)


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
		segments := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = SHADOW_OFF
	add_child(instance)
	return instance


func _solid_on(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = pos
	body.add_child(collision)


static func _tint(key: String, base: StandardMaterial3D, color: Color) -> StandardMaterial3D:
	if not _mats.has(key):
		var material := base.duplicate() as StandardMaterial3D
		material.albedo_color = color
		_mats[key] = material
	return _mats[key]


static func _glow(key: String, color: Color, energy: float) -> StandardMaterial3D:
	if not _mats.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.35
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = energy
		_mats[key] = material
	return _mats[key]


func _process(delta: float) -> void:
	_tick += delta
	if _tick < CHECK_PERIOD:
		return
	_tick = 0.0
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null:
		update_activation(_player.global_position)


## Activa o duerme la plaza comparando distancias al cuadrado, sin asignar nada.
func update_activation(at: Vector3) -> void:
	var dx := at.x - global_position.x
	var dz := at.z - global_position.z
	var awake := dx * dx + dz * dz <= SLEEP_SQR
	if awake == _awake:
		return
	_awake = awake
	visible = awake
	for npc in _npcs:
		if is_instance_valid(npc):
			npc.process_mode = Node.PROCESS_MODE_INHERIT if awake \
				else Node.PROCESS_MODE_DISABLED


func is_awake() -> bool:
	return _awake


func ambient_npcs() -> Array[Node3D]:
	return _npcs
