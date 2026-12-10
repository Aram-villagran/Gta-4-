extends Node3D
## Pool Party SFW: monta el layout del muelle, puebla 12 NPCs del rig con
## NpcAppearance y anima bailes/descanso con una fase escalar compartida.
## Duerme a más de 90 m: invisible y con los NPCs en PROCESS_MODE_DISABLED.

const Layout := preload("res://scripts/world/pool_party_layout.gd")
const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")
const CENTER := Vector3(312.0, 0.4, 0.0)
const SLEEP_SQR := 90.0 * 90.0
const CHECK_PERIOD := 0.25
const POSE_STEP := 0.05
const PRICE := 20
const HEAL := 25.0
const COOLDOWN_BASE := 3.5
const COOLDOWN_MAX := 14.0
const REACH := 2.8
## [x, y, z, yaw, vaivén] en coordenadas locales del muelle.
const SPOTS: Array = [
	[0.0, 1.1, -18.7, 0.0, 0.10],
	[0.0, 0.9, 20.6, PI, 0.05],
	[-11.8, 0.9, 22.8, PI, 0.0],
	[11.8, 0.9, 22.8, PI, 0.0],
	[-8.6, 0.9, -5.5, 0.4, 0.40],
	[-8.6, 0.9, 3.0, -0.5, 0.35],
	[8.6, 0.9, -3.5, 2.7, 0.42],
	[8.6, 0.9, 6.0, -2.6, 0.38],
	[-11.9, 0.9, -13.0, 1.2, 0.08],
	[-11.9, 0.9, 13.0, -1.2, 0.07],
	[11.9, 0.9, 0.0, 1.6, 0.08],
	[11.9, 0.9, -13.0, -1.4, 0.06],
]

var _layout = null
var _bar = null
var _npcs: Array[Node3D] = []
var _base_yaw := PackedFloat32Array()
var _base_y := PackedFloat32Array()
var _sway := PackedFloat32Array()
var _offset := PackedFloat32Array()
var _anchor := CENTER
var _player: Node3D = null
var _awake := true
var _phase := 0.0
var _tick := 0.0
var _pose_tick := 0.0
var _cooldown := 0.0
var _level := 0
var _built := false

class BarStall extends StaticBody3D:
	var module_ref = null
	func get_prompt(player) -> String:
		return module_ref.bar_prompt(player)
	func interact(player) -> String:
		return module_ref.buy_drink(player)


func setup(anchor: Vector3 = CENTER) -> void:
	_anchor = anchor


func _ready() -> void:
	add_to_group(&"pool_party_zone")
	position = _anchor
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_layout = Layout.new()
	_layout.name = "PoolPartyLayout"
	_layout.setup(Vector3.ZERO)  # el layout ya cuelga de la zona anclada al muelle
	add_child(_layout)
	var anchor: Node3D = _layout.bar_anchor()
	_bar = BarStall.new()
	_bar.name = "ColdDrinkBar"
	_bar.module_ref = self
	_bar.add_to_group(&"interactables")
	anchor.add_child(_bar)
	for i in SPOTS.size():
		var spot: Array = SPOTS[i]
		var npc := _make_npc(Vector3(spot[0], spot[1], spot[2]), float(spot[3]), 8400 + i)
		_base_yaw.append(float(spot[3]))
		_base_y.append(float(spot[1]))
		_sway.append(float(spot[4]))
		_offset.append(float(i) * 0.73)
		_npcs.append(npc)


func _make_npc(pos: Vector3, yaw: float, seed_id: int) -> Node3D:
	var npc := Node3D.new()
	npc.name = "PoolNpc%d" % (_npcs.size() + 1)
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
	return npc


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
	_tick += delta
	if _tick >= CHECK_PERIOD:
		_tick = 0.0
		if _player == null or not is_instance_valid(_player):
			_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player != null:
			update_activation(_player.global_position)
	if not _awake:
		return
	_phase = fmod(_phase + delta, TAU)
	_pose_tick += delta
	if _pose_tick >= POSE_STEP:
		_pose_tick = 0.0
		_pose()


## Ciclos ligeros: un escalar de fase mueve giro y altura de los 12 NPCs.
func _pose() -> void:
	for i in _npcs.size():
		var npc := _npcs[i]
		if not is_instance_valid(npc):
			continue
		var angle := _phase + _offset[i]
		npc.rotation.y = _base_yaw[i] + sin(angle) * _sway[i]
		npc.position.y = _base_y[i] + sin(angle * 2.0) * _sway[i] * 0.08


## Activa o duerme la fiesta comparando distancias al cuadrado, sin asignar nada.
func update_activation(at: Vector3) -> void:
	var dx := at.x - global_position.x
	var dz := at.z - global_position.z
	var awake := dx * dx + dz * dz <= SLEEP_SQR
	if awake == _awake:
		return
	_awake = awake
	visible = awake
	if _layout != null:
		_layout.process_mode = Node.PROCESS_MODE_INHERIT if awake \
			else Node.PROCESS_MODE_DISABLED
	for npc in _npcs:
		if is_instance_valid(npc):
			npc.process_mode = Node.PROCESS_MODE_INHERIT if awake \
				else Node.PROCESS_MODE_DISABLED


func bar_prompt(player) -> String:
	if _bar == null or player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_to(_bar.global_position) > REACH:
		return ""
	if _cooldown > 0.0:
		return "E — Bebida en %.1f s" % _cooldown
	return "E — Pedir bebida fría ($20)"


func buy_drink(player) -> String:
	if _bar == null or player == null or not is_instance_valid(player) \
			or not player.has_method("heal"):
		return "Acércate a la barra"
	if player.global_position.distance_to(_bar.global_position) > REACH:
		return "Acércate a la barra"
	if _cooldown > 0.0:
		return "Espera %.1f s" % _cooldown
	if not GlobalMoney.spend(PRICE):
		return "Sin dinero"
	player.heal(HEAL)
	_level = mini(_level + 1, 4)
	_cooldown = minf(COOLDOWN_BASE * float(_level), COOLDOWN_MAX)
	return "Bebida fría · +%d HP (-$%d)" % [int(HEAL), PRICE]


func is_awake() -> bool:
	return _awake


func ambient_npcs() -> Array[Node3D]:
	return _npcs


func bar_stall():
	return _bar


func cooldown_left() -> float:
	return _cooldown


func layout():
	return _layout
