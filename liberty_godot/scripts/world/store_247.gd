extends Node3D
## Tienda 24/7 de la esquina: fachada de neón, pasillo con cuatro estanterías
## destructibles, nevera de snacks y caja registradora. El interior vive bajo
## tierra, se construye una sola vez y solo se muestra mientras el jugador está
## dentro. Los autoloads se buscan en el árbol para compilar en herramientas.
const PROMPT_RANGE := 3.0
const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")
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
var _rob_cooldown_ends_ms := 0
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
	_rob_cooldown_ends_ms = Time.get_ticks_msec() + int(ROB_COOLDOWN_SEC * 1000.0)
	var amount: int = HAULS[_robbery_index % HAULS.size()]
	_robbery_index += 1
	_add_money(amount)
	_play_alarm(actor.global_position)
	_set_stars(2)
	_set_neon(ALARM)
	return amount
## Segundos de cooldown de robo restantes (persiste entre visitas y respawns).
func rob_cooldown_remaining() -> float:
	return maxf(float(_rob_cooldown_ends_ms - Time.get_ticks_msec()) / 1000.0, 0.0)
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
	var p: Vector3 = actor.global_position
	return Vector2(p.x - target.x, p.z - target.z).length()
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
	_neon = _material(NEON, 4.0)
	_panel = _material(Color(0.05, 0.06, 0.07), 0.0)
	_build_facade()
	_build_interior()
func _build_facade() -> void:
	_add_static(self, "Facade", Vector3(8.0, 4.0, 0.6),
		Vector3(0.0, 2.0, 0.0), PbrMaterials.plaster())
	_add_mesh(self, "StoreWindow", Vector3(3.1, 1.5, 0.12),
		Vector3(-2.2, 2.15, -0.34), _panel)
	_add_mesh(self, "DoorGlass", Vector3(1.5, 2.5, 0.12),
		Vector3(0.0, 1.25, -0.34), _panel)
	_add_mesh(self, "DoorHandle", Vector3(0.07, 0.5, 0.07),
		Vector3(0.55, 1.2, -0.42), PbrMaterials.metal())
	_add_mesh(self, "Awning", Vector3(8.4, 0.14, 1.2),
		Vector3(0.0, 3.72, -0.85), _panel)
	_add_mesh(self, "NeonStrip", Vector3(7.4, 0.09, 0.09),
		Vector3(0.0, 3.02, -0.42), _neon)
	_add_label(self, "24/7", Vector3(0.0, 3.4, -0.5), NEON, 0.02)
	ThresholdSlab.build(self, Vector3(0.0, -0.17, -1.6), Vector3(5.0, 0.3, 3.4))
	var light := OmniLight3D.new()
	light.name = "SignLight"
	light.light_color = NEON
	light.light_energy = 2.6
	light.omni_range = 8.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, 3.3, -1.2)
	add_child(light)
func _build_interior() -> void:
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.visible = false
	_interior.set_process(false)
	add_child(_interior)
	_interior.global_position = Vector3(_anchor.x, INTERIOR_Y, _anchor.z)
	var concrete := PbrMaterials.concrete()
	var plaster := PbrMaterials.plaster()
	_add_static(_interior, "Floor", Vector3(14.0, 0.3, 10.0),
		Vector3(0.0, -0.15, 0.0), concrete)
	_add_static(_interior, "Ceiling", Vector3(14.0, 0.2, 10.0),
		Vector3(0.0, 3.1, 0.0), _panel)
	_add_static(_interior, "BackWall", Vector3(14.0, 3.2, 0.3),
		Vector3(0.0, 1.6, -4.85), plaster)
	for side in [-1.0, 1.0]:
		_add_static(_interior, "SideWall%d" % int(side), Vector3(0.3, 3.2, 10.0),
			Vector3(float(side) * 6.85, 1.6, 0.0), plaster)
		_add_static(_interior, "FrontWall%d" % int(side),
			Vector3(6.2, 3.2, 0.3), Vector3(float(side) * 3.9, 1.6, 4.85), plaster)
		_add_static(_interior, "Fridge%d" % int(side), Vector3(1.6, 2.6, 0.9),
			Vector3(float(side) * 5.8, 1.3, -3.9), PbrMaterials.metal())
	_add_static(_interior, "Lintel", Vector3(1.6, 0.8, 0.3),
		Vector3(0.0, 2.8, 4.85), plaster)
	_add_static(_interior, "Counter", Vector3(6.0, 1.0, 0.9),
		Vector3(0.0, 0.5, -3.9), PbrMaterials.wood())
	_add_mesh(_interior, "Register", Vector3(0.9, 0.55, 0.6),
		Vector3(2.1, 1.28, -3.9), _panel)
	_add_mesh(_interior, "RegisterGlow", Vector3(0.7, 0.06, 0.4),
		Vector3(2.1, 1.6, -3.9), _neon)
	for i in SHELF_COUNT:
		_build_shelf(i)
	_add_label(_interior, "ABIERTO 24 H", Vector3(0.0, 2.1, -3.9), NEON, 0.006, 56)
	_add_label(_interior, "SALIDA", Vector3(0.0, 2.55, 4.55), NEON, 0.006, 56)
	for i in 3:
		var lamp := OmniLight3D.new()
		lamp.name = "Lamp%d" % i
		lamp.light_color = LAMP
		lamp.light_energy = 2.2
		lamp.omni_range = 8.0
		lamp.shadow_enabled = false
		lamp.position = Vector3(-3.5 + 3.5 * float(i), 2.75, 0.4)
		_interior.add_child(lamp)
func _build_shelf(index: int) -> void:
	var x := -4.5 + SHELF_SPACING * float(index)
	var shelf := _add_static(_interior, "Shelf%d" % index,
		Vector3(2.2, 1.8, 0.7), Vector3(x, 0.9, -0.9), PbrMaterials.metal())
	_shelf_meshes.append(shelf.get_child(0) as MeshInstance3D)
	_shelf_shapes.append(shelf.get_child(1) as CollisionShape3D)
	_add_label(_interior, "OFERTA", Vector3(x, 2.1, -0.9), NEON, 0.006, 56)
func _material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = energy
	return material
func _add_label(parent: Node3D, text: String, pos: Vector3, color: Color,
		pixel: float, font_size := 96) -> void:
	var label := Label3D.new()
	label.text = text
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.font_size = font_size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.02, 0.03, 0.02)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	parent.add_child(label)
## Patrón de club nocturno: StaticBody3D + BoxShape3D + malla hija con BoxMesh.
func _add_static(parent: Node3D, box_name: String, size: Vector3, pos: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	parent.add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
func _add_mesh(parent: Node3D, box_name: String, size: Vector3, pos: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	parent.add_child(instance)
	return instance
