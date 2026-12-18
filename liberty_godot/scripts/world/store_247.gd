extends Node3D
## Tienda 24/7: fachada de neón, pasillo con estanterías, nevera y caja.
## El interior vive bajo tierra y solo se muestra con el jugador dentro.
const PROMPT_RANGE := 3.0
const Store247Builder := preload("res://scripts/world/store_247_builder.gd")
const SimClockScript := preload("res://scripts/core/sim_clock.gd")
const COST_SNACK := 15
const SNACK_HEALTH := 35.0
const SHELF_COUNT := 4
const SHELF_SPACING := 3.0
const INTERIOR_Y := -200.0
const DOOR_OFFSET := Vector3(0.0, 0.0, -0.34)
const ENTRY_OFFSET := Vector3(0.0, 0.92, 3.6)
const HAULS: Array[int] = [250, 310, 385, 450]
## Cooldown de robo persistente (T16): ni reentrar ni reaparecer lo borra.
const ROB_COOLDOWN_SEC := 60.0
const REGISTER_OFFSET := Vector3(2.1, 0.0, -3.9)
const NEON := Color(0.18, 1.0, 0.45)
const ALARM := Color(1.0, 0.12, 0.12)
const LAMP := Color(1.0, 0.95, 0.82)
var _anchor := Vector3.ZERO
var _anchored := false
var _built := false
var _inside := false
var _robbed := false
var _robbery_index := 0
var _rob_cooldown_ends_sec := 0.0
var _sim_clock = SimClockScript.new()
var _return_position := Vector3.ZERO
var _interior: Node3D = null
var _shelf_meshes: Array[MeshInstance3D] = []
var _shelf_shapes: Array[CollisionShape3D] = []
var _neon: StandardMaterial3D
var _panel: StandardMaterial3D
func _enter_tree() -> void:
	add_to_group("interactables")
	add_to_group("store_247")
func _ready() -> void:
	var signals: Node = get_node_or_null("/root/GlobalSignals")
	if signals != null and not signals.is_connected("player_respawned", _on_player_respawned):
		signals.connect("player_respawned", _on_player_respawned)
	if _anchored:
		_build()
func _process(delta: float) -> void: _sim_clock.tick(delta)
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	_anchored = true
	position = anchor
	if is_inside_tree():
		_build()
## Texto del HUD: entrar por la puerta, robar en la caja y salir por el umbral.
func get_prompt(player) -> String:
	var actor := _player_or_null(player)
	if actor == null or _interior == null:
		return ""
	if _inside:
		if _can_rob_at(actor):
			return "E — Vaciar la caja registradora"
		if _flat_distance(actor, _entry_position()) <= PROMPT_RANGE:
			return "E — Salir de la tienda 24/7"
		return ""
	if _flat_distance(actor, door_position()) > PROMPT_RANGE: return ""
	return "E — Entrar a la tienda 24/7"
func interact(player) -> String:
	var actor := _player_or_null(player)
	if actor == null or _interior == null:
		return ""
	if not _inside:
		return _enter(actor)
	if _can_rob_at(actor):
		var amount := rob(actor)
		return "Caja vacía · +$%d" % amount if amount > 0 else "La caja ya está vacía"
	return _leave(actor)
func inside() -> bool: return _inside
func interior() -> Node3D: return _interior
func door_position() -> Vector3: return _anchor + DOOR_OFFSET
## Vacía la caja una vez por visita, con cooldown persistente (T16) y determinista.
func rob(player) -> int:
	var actor := _player_or_null(player)
	if actor == null or _robbed or rob_cooldown_remaining() > 0.0:
		return 0
	_robbed = true
	_rob_cooldown_ends_sec = _sim_clock.now_sec + ROB_COOLDOWN_SEC
	var amount: int = HAULS[_robbery_index % HAULS.size()]
	_robbery_index += 1
	_add_money(amount)
	_play_alarm(actor.global_position)
	_set_stars(2)
	_set_neon(ALARM)
	return amount
## Segundos de cooldown de robo restantes (persiste entre visitas y respawns).
func rob_cooldown_remaining() -> float:
	return maxf(_rob_cooldown_ends_sec - _sim_clock.now_sec, 0.0)
## ¿Está el actor en la caja registradora y puede robar ahora mismo?
func _can_rob_at(actor: Node3D) -> bool:
	return not _robbed and rob_cooldown_remaining() <= 0.0 and _flat_distance(actor, _register_position()) <= PROMPT_RANGE
func _register_position() -> Vector3: return _interior.global_position + REGISTER_OFFSET
## Al reaparecer el jugador ya no está dentro (T17), el cooldown no se reinicia (T16).
func _on_player_respawned() -> void:
	_inside = false
	_robbed = false
	if _interior != null:
		_interior.visible = false
		_interior.set_process(false)
## Botiquín/snack de la nevera: cura 35 puntos de salud por $15.
func buy_snack(player) -> String:
	var actor := _player_or_null(player)
	if actor == null or not actor.has_method("heal"):
		return "No hay jugador a quien vender"
	var money := get_node_or_null("/root/GlobalMoney")
	if money == null or int(money.get("money")) < COST_SNACK:
		return "No tienes dinero"
	if not bool(money.call("spend", COST_SNACK)):
		return "No tienes dinero"
	actor.call("heal", SNACK_HEALTH)
	return "Salud restaurada · -$%d" % COST_SNACK
func shelves() -> int: return _shelf_meshes.size()
## Rompe una estantería: oculta la malla y desactiva su colisión una sola vez.
func smash_shelf(index: int) -> bool:
	if index < 0 or index >= _shelf_meshes.size(): return false
	if not _shelf_meshes[index].visible: return false
	_shelf_meshes[index].visible = false
	_shelf_shapes[index].disabled = true
	return true
func _enter(actor: Node3D) -> String:
	_return_position = actor.global_position
	_inside = true
	_robbed = false
	_interior.visible = true
	_interior.set_process(true)
	actor.global_position = _entry_position()
	_zero_velocity(actor)
	_set_neon(NEON)
	return "Entras a la tienda 24/7 · pasillo, nevera y caja registradora"
func _leave(actor: Node3D) -> String:
	_inside = false
	_interior.visible = false
	_interior.set_process(false)
	actor.global_position = _return_position
	_zero_velocity(actor)
	return "Sales de la tienda 24/7"
func _player_or_null(player) -> Node3D:
	if player is Node3D and is_instance_valid(player): return player as Node3D
	if not is_inside_tree(): return null
	return get_tree().get_first_node_in_group("player") as Node3D
func _flat_distance(actor: Node3D, target: Vector3) -> float:
	return Vector2(actor.global_position.x - target.x, actor.global_position.z - target.z).length()
func _entry_position() -> Vector3: return _interior.global_position + ENTRY_OFFSET
func _zero_velocity(actor: Node3D) -> void:
	if "velocity" in actor: actor.set("velocity", Vector3.ZERO)
func _add_money(amount: int) -> void:
	var money := get_node_or_null("/root/GlobalMoney")
	if money != null and money.has_method("add"): money.call("add", amount)
func _play_alarm(position3: Vector3) -> void:
	var sfx := get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("play_hiss"): sfx.call("play_hiss", position3)
func _set_stars(level: int) -> void:
	var wanted := get_node_or_null("/root/WantedManager")
	if wanted != null and wanted.has_method("set_stars"): wanted.call("set_stars", level)
func _set_neon(color: Color) -> void:
	if _neon == null: return
	_neon.albedo_color = color
	_neon.emission = color
func _build() -> void:
	if _built: return
	_built = true
	var built := Store247Builder.build(self, _anchor, INTERIOR_Y,
		SHELF_COUNT, SHELF_SPACING, NEON, LAMP, _shelf_meshes, _shelf_shapes)
	_neon = built["neon"] as StandardMaterial3D
	_panel = built["panel"] as StandardMaterial3D
	_interior = built["interior"] as Node3D
