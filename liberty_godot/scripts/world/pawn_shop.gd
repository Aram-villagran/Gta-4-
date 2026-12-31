extends Node3D
## Casa de empeño y mercado negro en un callejón: fachada estrecha de ladrillo
## con rótulo luminoso e interior propio 200 m bajo tierra. Compra munición y
## chalecos con descuento, paga por chatarra y permite entrar y salir con la E.
const GROUP := "pawn_shop"
const INTERACT_RANGE := 3.0
const INSIDE_RANGE := 2.0
const PRICE_AMMO := 70
const PRICE_VEST := 84
const SCRAP_PRICE := 60
const SCRAP_META := "liberty_scrap"
const VEST_ARMOR := 100.0
const MAX_ARMOR := 100.0
## Piezas en la caja de chatarra del local: la E las recoge (add_scrap).
const CRATE_STOCK := 3
const INTERIOR_Y := -200.0
const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")
const MxDistrictEconomy := preload("res://scripts/world/mx_district_economy.gd")
const DOOR_OFFSET := Vector3(0.0, 0.0, 0.6)
const ENTRY_OFFSET := Vector3(0.0, 1.2, 1.3)
const STATIONS := {
	"exit": Vector3(0.0, 0.2, 3.2),
	"ammo": Vector3(-2.0, 0.1, -0.6),
	"vest": Vector3(0.0, 0.1, -0.6),
	"scrap": Vector3(3.3, 0.1, 1.4)}
var _anchor := Vector3.ZERO
var _interior: Node3D = null
var _brick: Material = PbrMaterials.brick()
var _metal: Material = PbrMaterials.metal()
var _concrete: Material = PbrMaterials.concrete()
var _inside := false
var _crate_stock := CRATE_STOCK
var _return_position := Vector3.ZERO
func _enter_tree() -> void:
	add_to_group(GROUP)
	add_to_group("interactables")
	position = _anchor
	var signals: Node = get_node_or_null("/root/GlobalSignals")
	if signals != null and not signals.is_connected("player_respawned", _on_player_respawned):
		signals.connect("player_respawned", _on_player_respawned)
## Coloca la tienda con el ancla en el centro de la fachada, a ras de acera.
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	position = anchor
	if _interior == null:
		_build_facade()
		_build_interior()
	_place_interior()
	_interior.visible = false
	_interior.set_process(false)
## "" si el jugador está a más de 3 m de la puerta o de cualquier puesto.
func get_prompt(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return ""
	if _inside:
		var here: Vector3 = actor.global_position
		var spot := _nearest_spot(_interior.to_local(here))
		if spot == "exit":
			return "E — Salir de la casa de empeño"
		return _spot_prompt(spot, actor)
	if _outside_distance(actor) > INTERACT_RANGE:
		return ""
	return "E — Entrar a la casa de empeño"
## Entra desde la calle. Dentro ejecuta el puesto más cercano o sale.
func interact(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "No hay jugador"
	if _inside:
		return _interact_inside(actor)
	if _outside_distance(actor) > INTERACT_RANGE:
		return "Acércate a la puerta"
	return _enter(actor)
func inside() -> bool: return _inside
func interior() -> Node3D: return _interior
func door_position() -> Vector3: return to_global(DOOR_OFFSET)
## Recarga todas las armas del jugador. Solo cobra si el sistema existe.
func buy_ammo(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "No hay comprador"
	var weapons = actor.get_node_or_null("WeaponSystem")
	if weapons == null or not weapons.has_method("refill_ammo"):
		return "No tienes armas que recargar"
	if not _spend(PRICE_AMMO):
		return "No tienes dinero"
	weapons.call("refill_ammo")
	return "Munición recargada"
## Chaleco pesado al máximo. Se rechaza sin cobro si ya está lleno.
func buy_heavy_vest(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "No hay comprador"
	if not actor.has_method("add_armor"):
		return "No puedes llevar chaleco"
	var current = actor.get("armor")
	if current != null and float(current) >= MAX_ARMOR:
		return "Ya llevas el chaleco al máximo"
	if not _spend(PRICE_VEST):
		return "No tienes dinero"
	actor.call("add_armor", VEST_ARMOR)
	return "Chaleco pesado equipado"
## Compra una pieza de chatarra al jugador. Cada pieza paga $60 (según el barrio).
func sell_scrap(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "No hay vendedor"
	var amount := _scrap_count(actor)
	if amount <= 0:
		return "No llevas nada que vender"
	var bank = _bank()
	if bank == null:
		return "No hay caja registradora"
	actor.set_meta(SCRAP_META, amount - 1)
	bank.add(price_of(SCRAP_PRICE))
	return "Vendido por $%d" % price_of(SCRAP_PRICE)
## Puesto de chatarra con la E: recoge una pieza de la caja (add_scrap) si vas
## sin ninguna y quedan, o vende una pieza si ya llevas alguna.
func _scrap_station(actor) -> String:
	if _scrap_count(actor) <= 0 and _crate_stock > 0:
		_crate_stock -= 1
		add_scrap(actor, 1)
		return "Recoges chatarra de la caja (%d quedan)" % _crate_stock
	return sell_scrap(actor)
## Suma chatarra al jugador (meta local) y devuelve el total acumulado.
func add_scrap(player, n: int = 1) -> int:
	var actor = _resolve_player(player)
	if actor == null:
		return 0
	var total := _scrap_count(actor) + maxi(n, 0)
	actor.set_meta(SCRAP_META, total)
	return total
func _interact_inside(actor) -> String:
	var here: Vector3 = actor.global_position
	match _nearest_spot(_interior.to_local(here)):
		"exit": return _leave(actor)
		"ammo": return buy_ammo(actor)
		"vest": return buy_heavy_vest(actor)
		"scrap": return _scrap_station(actor)
	return "Acércate al mostrador"
func _enter(actor) -> String:
	_return_position = actor.global_position
	_inside = true
	_interior.visible = true
	_interior.set_process(true)
	actor.global_position = _interior.global_position + ENTRY_OFFSET
	if actor is CharacterBody3D:
		actor.velocity = Vector3.ZERO
	return "Entras en la casa de empeño"
func _leave(actor) -> String:
	_inside = false
	_interior.visible = false
	_interior.set_process(false)
	actor.global_position = _return_position
	if actor is CharacterBody3D:
		actor.velocity = Vector3.ZERO
	return "Sales de la casa de empeño"
## Al reaparecer el jugador en el hospital ya no está dentro (T17).
func _on_player_respawned() -> void:
	_inside = false
	if _interior != null:
		_interior.visible = false
		_interior.set_process(false)
func _outside_distance(actor) -> float:
	var here: Vector3 = actor.global_position
	var offset := here - door_position()
	offset.y = 0.0
	return offset.length()
## Identificador del puesto más cercano dentro del local, o "".
func _nearest_spot(local: Vector3) -> String:
	var best := ""
	var best_distance := INF
	for kind in STATIONS:
		var point: Vector3 = STATIONS[kind]
		var distance := Vector2(local.x - point.x, local.z - point.z).length()
		if distance <= INSIDE_RANGE and distance < best_distance:
			best_distance = distance
			best = str(kind)
	return best
func _spot_prompt(spot: String, actor = null) -> String:
	match spot:
		"ammo": return "E — Munición especial ($%d)" % price_of(PRICE_AMMO)
		"vest": return "E — Chaleco pesado ($%d)" % price_of(PRICE_VEST)
		"scrap":
			if actor != null and _scrap_count(actor) <= 0 and _crate_stock > 0:
				return "E — Recoger chatarra de la caja"
			return "E — Vender chatarra ($%d)" % price_of(SCRAP_PRICE)
	return ""
## Tarifa del barrio donde está el local: la misma en rótulos, avisos y caja.
func price_of(base: int) -> int: return MxDistrictEconomy.price_at(base, _anchor)
func _spend(base: int) -> bool:
	var bank = _bank()
	return bank != null and bank.spend(price_of(base))
func _bank():
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root.get_node_or_null("GlobalMoney") if loop != null else null
func _scrap_count(player) -> int:
	if player == null or not is_instance_valid(player):
		return 0
	return int(player.get_meta(SCRAP_META, 0))
func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if is_inside_tree():
		var found = get_tree().get_first_node_in_group("player")
		if found != null:
			return found
	return null
func _place_interior() -> void:
	if _interior != null:
		_interior.position = Vector3(0.0, INTERIOR_Y - _anchor.y, 0.0)
func _build_facade() -> void:
	_static_box(self, "Facade", Vector3(5.0, 4.0, 0.6), Vector3(0.0, 2.0, 0.0), _brick)
	_mesh_box(self, "ShopDoor", Vector3(1.3, 2.4, 0.08), Vector3(0.9, 1.2, 0.34), _metal)
	_mesh_box(self, "Window", Vector3(1.6, 1.1, 0.06), Vector3(-1.5, 2.0, 0.34), _metal)
	_mesh_box(self, "Bar", Vector3(1.7, 0.06, 0.06), Vector3(-1.5, 2.0, 0.4), _metal)
	_mesh_box(self, "SignBoard", Vector3(4.3, 0.85, 0.1), Vector3(0.0, 3.35, 0.36), _metal)
	_add_light(self, Vector3(0.0, 3.2, 1.1), Color(1.0, 0.66, 0.25), 3.2, 8.0)
	ThresholdSlab.build(self, Vector3(0.9, -0.17, 1.4), Vector3(4.0, 0.3, 2.8))
func _build_interior() -> void:
	_interior = Node3D.new()
	_interior.name = "PawnShopInterior"
	add_child(_interior)
	var room := _interior
	_static_box(room, "Floor", Vector3(10.0, 0.2, 8.0), Vector3(0.0, -0.1, 0.0),
		_concrete)
	_static_box(room, "Ceiling", Vector3(10.0, 0.2, 8.0), Vector3(0.0, 3.5, 0.0),
		_concrete)
	_static_box(room, "BackWall", Vector3(10.0, 3.6, 0.3), Vector3(0.0, 1.8, -4.0),
		_brick)
	_static_box(room, "FrontWall", Vector3(10.0, 3.6, 0.3), Vector3(0.0, 1.8, 4.0),
		_brick)
	for side in [-1.0, 1.0]:
		_static_box(room, "SideWall%d" % int(side), Vector3(0.3, 3.6, 8.0),
			Vector3(side * 5.0, 1.8, 0.0), _brick)
	_static_box(room, "Counter", Vector3(6.0, 1.1, 0.9), Vector3(0.0, 0.55, -1.6),
		_metal)
	_static_box(room, "Shelves", Vector3(7.0, 2.2, 0.35), Vector3(0.0, 1.1, -3.75),
		_metal)
	_static_box(room, "ScrapCrate", Vector3(1.2, 0.8, 1.0), Vector3(3.3, 0.4, 2.2),
		_metal)
	_add_label(room, "MUNICIÓN ESPECIAL\n$%d" % price_of(PRICE_AMMO), Vector3(-2.0, 1.75, -1.05), 40)
	_add_label(room, "CHALECO PESADO\n$%d" % price_of(PRICE_VEST), Vector3(0.0, 1.75, -1.05), 40)
	_add_label(room, "CHATARRA\n$%d" % price_of(SCRAP_PRICE), Vector3(3.3, 1.6, 1.35), 40)
	_add_label(room, "SALIDA", Vector3(0.0, 2.6, 3.7), 56)
	_add_light(room, Vector3(0.0, 3.1, -1.0), Color(1.0, 0.78, 0.5), 3.2, 9.0)
	_add_light(room, Vector3(3.0, 2.9, 1.6), Color(0.62, 0.85, 1.0), 2.2, 7.0)
func _static_box(parent: Node3D, box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	parent.add_child(body)
	_mesh_box(body, "Mesh", size, Vector3.ZERO, material)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
func _mesh_box(parent: Node3D, box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
func _add_label(parent: Node3D, text: String, position3: Vector3, font_size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	var green := text == "SALIDA" or text.begins_with("CHATARRA")
	label.modulate = Color(0.65, 1.0, 0.7) if green else Color(1.0, 0.8, 0.4)
	label.outline_size = 9
	label.position = position3
	# Fijo a su pared, de cara al cuarto: la salida al frente y la chatarra a un lado.
	label.rotation.y = PI if text == "SALIDA" else -PI * 0.5 if position3.z > 0.0 else 0.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
func _add_light(parent: Node3D, position3: Vector3, color: Color, energy: float,
		range_m: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	light.position = position3
	parent.add_child(light)
