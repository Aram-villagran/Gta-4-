extends Node3D
## Puesto de vigilancia en el bloque (3,0) NE (x 79..88, z -64..-49): garita,
## barricadas, balizas emisivas y dos oficiales del rig. No invade la calzada.
## Duerme a más de 80 m: invisible y sin procesar.

const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")
const CENTER := Vector3(83.5, 0.18, -56.5)
const SLEEP_SQR := 80.0 * 80.0
const CHECK_PERIOD := 0.25
const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _mats := {}
static var _officer_mats := {}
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
	add_to_group(&"urban_checkpoint_plaza")
	position = _anchor
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_body = StaticBody3D.new()
	_body.name = "CheckpointCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_booth()
	_barrier(-2.6, -5.9)
	_barrier(2.6, -5.9)
	_beacon(-4.0, -6.6)
	_beacon(4.0, -6.6)
	_npc(Vector3(-1.4, 0.0, -1.8), PI, 7301, true)
	_npc(Vector3(1.5, 0.0, 0.2), PI, 7302, true)


func _booth() -> void:
	var wall := PbrMaterials.plaster()
	var dark := _mat("booth_dark", Color(0.18, 0.20, 0.24), 0.0, PbrMaterials.metal())
	_box(Vector3(3.8, 0.25, 3.2), Vector3(0.0, 0.125, 4.6), PbrMaterials.concrete())
	_box(Vector3(3.6, 2.6, 3.0), Vector3(0.0, 1.55, 4.6), wall)
	_box(Vector3(4.2, 0.22, 3.6), Vector3(0.0, 2.95, 4.6), dark)
	_box(Vector3(2.0, 0.9, 0.08), Vector3(0.0, 1.85, 3.06),
		_mat("booth_window", Color(0.55, 0.80, 1.0), 1.6))
	_box(Vector3(0.9, 2.0, 0.08), Vector3(0.0, 1.2, 3.06), dark)
	_solid(Vector3(3.6, 2.7, 3.0), Vector3(0.0, 1.55, 4.6))


func _barrier(x: float, z: float) -> void:
	var red := _mat("barrier_red", Color(0.75, 0.10, 0.08), 0.0, PbrMaterials.metal())
	var white := _mat("barrier_white", Color(0.92, 0.92, 0.90), 0.0, PbrMaterials.metal())
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.12, 1.15, 0.5), Vector3(x + sx * 1.05, 0.575, z),
			PbrMaterials.metal())
	_box(Vector3(2.5, 0.28, 0.14), Vector3(x, 0.95, z), red)
	for i in 3:
		_box(Vector3(0.32, 0.28, 0.16), Vector3(x - 0.8 + i * 0.8, 0.95, z), white)
	_solid(Vector3(2.5, 1.15, 0.5), Vector3(x, 0.575, z))


func _beacon(x: float, z: float) -> void:
	var orange := _mat("beacon", Color(1.0, 0.45, 0.06), 3.2)
	_box(Vector3(0.42, 0.12, 0.42), Vector3(x, 0.06, z), PbrMaterials.metal())
	_cyl(0.16, 0.9, Vector3(x, 0.58, z), orange, 10)
	_box(Vector3(0.28, 0.14, 0.28), Vector3(x, 1.08, z), orange)
	_solid(Vector3(0.42, 1.2, 0.42), Vector3(x, 0.6, z))
	var light := OmniLight3D.new()
	light.name = "BeaconLight"
	light.position = Vector3(x, 1.1, z)
	light.light_color = Color(1.0, 0.42, 0.06)
	light.light_energy = 1.8
	light.omni_range = 7.0
	light.shadow_enabled = false
	add_child(light)


func _npc(pos: Vector3, yaw: float, seed_id: int, officer: bool) -> void:
	var npc := Node3D.new()
	npc.name = "AmbientNpc%d" % (_npcs.size() + 1)
	npc.position = pos
	npc.rotation.y = yaw
	npc.set_meta(&"npc_seed", seed_id)
	npc.add_to_group(&"pedestrians")
	var visual: Node3D = RigVisual.new()
	visual.name = "Visual"
	visual.set("role", "officer" if officer else "civil")
	npc.add_child(visual)
	add_child(npc)
	npc.remove_from_group(&"pedestrians")
	NpcAppearance.apply(npc)
	if officer:
		_officer_tint(npc)
	_npcs.append(npc)


static func _officer_tint(npc: Node3D) -> void:
	var visual := npc.get_node_or_null("Visual")
	if visual == null:
		return
	var source := visual.call("get_body_material") as StandardMaterial3D
	if source == null:
		return
	var key := source.get_instance_id()
	if not _officer_mats.has(key):
		var material := source.duplicate() as StandardMaterial3D
		material.albedo_color = source.albedo_color * Color(0.55, 0.65, 1.40)
		_officer_mats[key] = material
	for node in npc.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.get_active_material(0) == source:
			mesh.set_surface_override_material(0, _officer_mats[key])


func _box(size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = SHADOW_OFF
	add_child(instance)
	return instance


func _cyl(radius: float, height: float, pos: Vector3, material: Material,
		segments := 12) -> MeshInstance3D:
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


func _solid(size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = pos
	_body.add_child(collision)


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
