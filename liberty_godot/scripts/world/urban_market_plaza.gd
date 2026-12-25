extends Node3D
## Mercado de plaza en el bloque (1,0) SO (x -38..-24, z -48..-36).
## Tres kioscos con toldo, cajas, tres NPCs del rig humanoide y un puesto de
## snacks interactivo. Duerme a más de 80 m: invisible y sin procesar.

const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")
const CENTER := Vector3(-31.0, 0.18, -42.0)
const SLEEP_SQR := 80.0 * 80.0
const CHECK_PERIOD := 0.25
const PRICE := 15
const HEAL := 20.0
const COOLDOWN_BASE := 3.0
const COOLDOWN_STEP := 3.0
const COOLDOWN_MAX := 12.0
const REACH := 2.6
const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _mats := {}
var _npcs: Array[Node3D] = []
var _anchor := CENTER
var _player: Node3D = null
var _stall = null
var _body: StaticBody3D = null
var _awake := true
var _tick := 0.0
var _cooldown := 0.0
var _level := 0
var _built := false

class SnackStall extends StaticBody3D:
	var module_ref = null
	func get_prompt(player) -> String:
		return module_ref.stall_prompt(player)
	func interact(player) -> String:
		return module_ref.buy_snack(player)


func setup(anchor: Vector3 = CENTER) -> void:
	_anchor = anchor


func _ready() -> void:
	add_to_group(&"urban_market_plaza")
	position = _anchor
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_body = StaticBody3D.new()
	_body.name = "MarketCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	var red := _mat("canopy_red", Color(0.72, 0.12, 0.10), 0.0, PbrMaterials.concrete())
	var green := _mat("canopy_green", Color(0.10, 0.42, 0.22), 0.0, PbrMaterials.concrete())
	var blue := _mat("canopy_blue", Color(0.12, 0.24, 0.55), 0.0, PbrMaterials.concrete())
	_kiosk(-4.3, -2.8, 2.8, 2.0, red)
	_kiosk(0.2, 3.2, 2.8, 1.8, blue)
	_kiosk(4.5, -3.0, 2.0, 2.0, green)
	_crates(Vector3(-6.0, 0.0, -0.6))
	_crates(Vector3(5.6, 0.0, 1.6))
	_lamp(-6.2, -5.2)
	_lamp(6.2, 5.2)
	_stall = SnackStall.new()
	_stall.name = "SnackStall"
	_stall.module_ref = self
	_stall.position = Vector3(0.2, 0.0, 3.2)
	_stall.collision_layer = 1
	_stall.collision_mask = 0
	_stall.add_to_group(&"interactables")
	_stall.add_to_group(&"food_stands")
	add_child(_stall)
	_npc(Vector3(0.2, 0.0, 4.5), PI, 7101)
	_npc(Vector3(-2.0, 0.0, 1.0), 0.6, 7102)
	_npc(Vector3(2.8, 0.0, 0.6), -0.7, 7103)


func _kiosk(cx: float, cz: float, width: float, depth: float, canopy: Material) -> void:
	_box(Vector3(width, 1.0, depth), Vector3(cx, 0.5, cz), PbrMaterials.wood())
	_box(Vector3(width + 0.12, 0.08, depth + 0.12), Vector3(cx, 1.04, cz), PbrMaterials.metal())
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.08, 2.5, 0.08),
				Vector3(cx + sx * width * 0.45, 1.3, cz + sz * depth * 0.45),
				PbrMaterials.metal())
	_box(Vector3(width + 0.5, 0.12, depth + 0.5), Vector3(cx, 2.55, cz), canopy)
	_box(Vector3(width + 0.55, 0.18, 0.06),
		Vector3(cx, 2.4, cz + depth * 0.5 + 0.22),
		_mat("trim", Color(0.92, 0.86, 0.62), 0.0, PbrMaterials.wood()))
	_solid(Vector3(width, 1.1, depth), Vector3(cx, 0.55, cz))


func _crates(base: Vector3) -> void:
	var wood := PbrMaterials.wood()
	for i in 3:
		var offset := Vector3(float(i % 2) * 0.78, 0.0, float(i / 2) * 0.78)
		_box(Vector3(0.7, 0.7, 0.7), base + offset + Vector3(0.0, 0.35, 0.0), wood)
	_box(Vector3(0.7, 0.7, 0.7), base + Vector3(0.39, 1.05, 0.0), wood)
	_solid(Vector3(1.6, 1.4, 1.0), base + Vector3(0.4, 0.7, 0.4))


func _lamp(x: float, z: float) -> void:
	var pos := Vector3(x, 0.0, z)
	_box(Vector3(0.12, 3.1, 0.12), pos + Vector3(0.0, 1.55, 0.0), PbrMaterials.metal())
	_box(Vector3(0.46, 0.16, 0.46), pos + Vector3(0.0, 3.14, 0.0),
		_mat("lamp", Color(1.0, 0.86, 0.55), 2.2))
	var light := OmniLight3D.new()
	light.name = "PlazaLight"
	light.position = pos + Vector3(0.0, 2.95, 0.0)
	light.light_color = Color(1.0, 0.82, 0.55)
	light.light_energy = 1.6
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
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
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


func stall_prompt(player) -> String:
	if _stall == null or player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_to(_stall.global_position) > REACH:
		return ""
	if _cooldown > 0.0:
		return "E — Snack en %.1f s" % _cooldown
	return "E — Comprar snack ($15)"


func buy_snack(player) -> String:
	if _stall == null or player == null or not is_instance_valid(player) \
			or not player.has_method("heal"):
		return "Acércate al puesto"
	if player.global_position.distance_to(_stall.global_position) > REACH:
		return "Acércate al puesto"
	if _cooldown > 0.0:
		return "Espera %.1f s" % _cooldown
	if not GlobalMoney.spend(PRICE):
		return "Sin dinero"
	player.heal(HEAL)
	_level = mini(_level + 1, 4)
	_cooldown = minf(COOLDOWN_BASE + COOLDOWN_STEP * float(_level - 1), COOLDOWN_MAX)
	return "Snack caliente · +%d HP (-$%d)" % [int(HEAL), PRICE]


func is_awake() -> bool:
	return _awake


func ambient_npcs() -> Array[Node3D]:
	return _npcs


func snack_stall():
	return _stall


func cooldown_left() -> float:
	return _cooldown
