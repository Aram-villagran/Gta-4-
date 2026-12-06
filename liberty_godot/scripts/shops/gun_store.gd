extends Node3D
## Tienda de armas procedural: local abierto con mostrador de madera, seis
## puestos etiquetados y una luz interior cálida. El ancla de `setup` es el
## centro de la fachada a la altura de la acera; el local se extiende hacia +X
## y atiende al jugador desde el oeste (-X). El chaleco se rechaza sin cobro si
## el jugador ya lleva el máximo; el resto de compras siempre aplican su efecto.
## No guarda referencias a nodos hijos: no hay estado persistente por compra.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")

const STATION_ORDER: Array[String] = [
	"ammo", "armor", "grenades", "molotov", "shotgun", "sniper"]
const PRICES := {
	"ammo": 60, "armor": 200, "grenades": 150,
	"molotov": 120, "shotgun": 400, "sniper": 900}
const PROMPT_NAMES := {
	"ammo": "munición", "armor": "chaleco antibalas", "grenades": "granadas",
	"molotov": "cóctel molotov", "shotgun": "escopeta", "sniper": "francotirador"}
const LABELS := {
	"ammo": "Munición", "armor": "Chaleco", "grenades": "Granadas",
	"molotov": "Molotov", "shotgun": "Escopeta", "sniper": "Sniper"}
const PURCHASE_TEXT := {
	"ammo": "Munición al máximo", "armor": "Chaleco antibalas comprado",
	"grenades": "Granadas compradas", "molotov": "Cócteles molotov comprados",
	"shotgun": "Escopeta comprada", "sniper": "Francotirador comprado"}
const WEAPON_INDEX := {
	"grenades": WeaponDefs.GRENADE, "molotov": WeaponDefs.MOLOTOV,
	"shotgun": WeaponDefs.SHOTGUN, "sniper": WeaponDefs.SNIPER}

const STORE_WIDTH := 8.0
const STORE_DEPTH := 6.0
const STORE_HEIGHT := 3.5
const INTERACT_RANGE := 2.2
const STATION_SPACING := 1.2
const STATION_X := 0.55
const MAX_ARMOR := 100.0

var _anchor := Vector3(94.0, 0.18, 25.0)
var _built := false
var _station_z: Array[float] = []
var _last_purchase := ""

func _enter_tree() -> void:
	add_to_group("gun_store")
	add_to_group("interactables")
	global_position = _anchor

func _ready() -> void:
	_build_store()

## Coloca la tienda en el mundo. El ancla es el centro de la fachada.
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	position = anchor

func _exit_tree() -> void:
	# Los hijos se liberan con la escena; solo se descarta el mensaje efímero.
	_last_purchase = ""

## Texto del puesto más cercano a 2.2 m o "" si el jugador está lejos.
func prompt_for(player) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return ""
	var item := nearest_station(actor.global_position)
	if item == "":
		return ""
	return "E — Comprar %s ($%d)" % [PROMPT_NAMES[item], int(PRICES[item])]

## Alias que usa el hub genérico de interacción.
func get_prompt(player = null) -> String:
	return prompt_for(player)

## Compra el puesto más cercano; sin jugador ni mostrador a mano no cobra.
func interact(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return _record("Acércate al mostrador")
	var item := nearest_station(actor.global_position)
	if item == "":
		return _record("Acércate al mostrador")
	return buy(item, actor)

## Compra explícita de un artículo. Cobra solo si hay dinero y el efecto puede
## aplicarse; ante cualquier fallo devuelve el importe (nunca cobra en vano).
func buy(item: String, player) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return _record("No hay comprador")
	if not PRICES.has(item):
		return _record("Artículo no disponible")
	var blocker := _purchase_block(item, actor)
	if blocker != "":
		return _record(blocker)
	var price: int = int(PRICES[item])
	if not GlobalMoney.spend(price):
		return _record("Sin dinero")
	if not _apply_purchase(item, actor):
		GlobalMoney.add(price)
		return _record("No se pudo completar la compra")
	return _record("%s ($%d)" % [PURCHASE_TEXT[item], price])

func prices() -> Dictionary:
	return PRICES.duplicate(true)

func station_names() -> Array:
	return STATION_ORDER.duplicate()

## Identificador del puesto más cercano dentro del alcance, o "".
func nearest_station(player_position: Vector3) -> String:
	if not _built:
		return ""
	var best := ""
	var best_distance := INTERACT_RANGE
	for i in STATION_ORDER.size():
		var station := to_global(Vector3(STATION_X, 0.0, _station_z[i]))
		var distance := Vector2(station.x - player_position.x,
			station.z - player_position.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = STATION_ORDER[i]
	return best

func last_purchase() -> String:
	return _last_purchase

func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if is_inside_tree():
		return get_tree().get_first_node_in_group("player")
	return null

func _record(message: String) -> String:
	_last_purchase = message
	return message

func _purchase_block(item: String, player) -> String:
	if item == "armor":
		if not player.has_method("add_armor"):
			return "No puedes llevar chaleco"
		var current_armor = player.get("armor")
		if current_armor != null and float(current_armor) >= MAX_ARMOR:
			return "Ya llevas el chaleco al máximo"
		return ""
	var weapons = player.get_node_or_null("WeaponSystem")
	if weapons == null or not weapons.has_method("refill_ammo"):
		return "No tienes sistema de armas"
	return ""

func _apply_purchase(item: String, player) -> bool:
	var weapons = player.get_node_or_null("WeaponSystem")
	match item:
		"ammo":
			if weapons == null or not weapons.has_method("refill_ammo"):
				return false
			weapons.refill_ammo()
			return true
		"armor":
			if not player.has_method("add_armor"):
				return false
			player.add_armor(MAX_ARMOR)
			return true
		"grenades", "molotov", "shotgun", "sniper":
			if weapons == null or not weapons.has_method("refill_ammo"):
				return false
			if weapons.has_method("_switch_weapon"):
				weapons._switch_weapon(_weapon_index(item))
			weapons.refill_ammo()
			return true
	return false

func _weapon_index(item: String) -> int:
	return int(WEAPON_INDEX.get(item, -1))

func _build_store() -> void:
	if _built:
		return
	_built = true
	var wood := _material(Color(0.36, 0.22, 0.12), 0.7, 0.0)
	var wood_top := _material(Color(0.52, 0.34, 0.18), 0.55, 0.0)
	var walls := _material(Color(0.18, 0.16, 0.15), 0.9, 0.05)
	var floors := _material(Color(0.24, 0.22, 0.20), 0.95, 0.0)
	var metal := _material(Color(0.12, 0.12, 0.13), 0.5, 0.4)
	var marker := _material(Color(1.0, 0.74, 0.25), 0.4, 0.1)
	marker.emission_enabled = true
	marker.emission = Color(1.0, 0.62, 0.16)
	marker.emission_energy_multiplier = 2.0

	# Suelo, tres paredes y techo: la fachada queda abierta hacia -X.
	_static_box("Floor", Vector3(STORE_DEPTH, 0.2, STORE_WIDTH),
		Vector3(STORE_DEPTH * 0.5, -0.1, 0.0), floors)
	_static_box("BackWall", Vector3(0.3, STORE_HEIGHT, STORE_WIDTH),
		Vector3(STORE_DEPTH - 0.15, STORE_HEIGHT * 0.5, 0.0), walls)
	for side in [-1.0, 1.0]:
		_static_box("SideWall%d" % int(side), Vector3(STORE_DEPTH, STORE_HEIGHT, 0.3),
			Vector3(STORE_DEPTH * 0.5, STORE_HEIGHT * 0.5,
				side * (STORE_WIDTH * 0.5 - 0.15)), walls)
	_static_box("Roof", Vector3(STORE_DEPTH + 0.2, 0.3, STORE_WIDTH + 0.2),
		Vector3(STORE_DEPTH * 0.5, STORE_HEIGHT + 0.15, 0.0), walls)

	# Rótulo exterior sobre la entrada, orientado hacia la acera (-X).
	_mesh_box("SignBoard", Vector3(0.12, 0.8, 7.2),
		Vector3(-0.08, STORE_HEIGHT - 0.35, 0.0), metal)
	var sign := _add_sign("StoreSign", "ARMERÍA",
		Vector3(-0.16, STORE_HEIGHT - 0.35, 0.0), -PI * 0.5)
	sign.font_size = 72
	sign.pixel_size = 0.008

	# Mostrador de madera frente a la acera y puestos a lo largo de él.
	_static_box("Counter", Vector3(0.8, 1.05, 7.2),
		Vector3(1.2, 0.525, 0.0), wood)
	_mesh_box("CounterTop", Vector3(0.95, 0.08, 7.3),
		Vector3(1.2, 1.09, 0.0), wood_top)
	_station_z.clear()
	for i in STATION_ORDER.size():
		var item: String = STATION_ORDER[i]
		var z := (float(i) - 2.5) * STATION_SPACING
		_station_z.append(z)
		_mesh_box("Marker%d" % i, Vector3(0.34, 0.06, 0.34),
			Vector3(1.2, 1.16, z), marker)
		_add_sign("Station%d" % i, "%s\n$%d" % [LABELS[item], int(PRICES[item])],
			Vector3(STATION_X, 2.0, z), 0.0, true)

	# Luz interior cálida; sin sombras para no encarecer la escena.
	var light := OmniLight3D.new()
	light.name = "InteriorLight"
	light.light_color = Color(1.0, 0.8, 0.52)
	light.light_energy = 3.0
	light.omni_range = 10.0
	light.shadow_enabled = false
	light.position = Vector3(STORE_DEPTH * 0.5, STORE_HEIGHT - 0.35, 0.0)
	add_child(light)

func _add_sign(sign_name: String, text: String, position3: Vector3,
		yaw: float, billboard: bool = false) -> Label3D:
	var label := Label3D.new()
	label.name = sign_name
	label.text = text
	label.font_size = 38
	label.pixel_size = 0.005
	label.modulate = Color(1.0, 0.94, 0.8)
	label.outline_size = 9
	label.outline_modulate = Color(0.06, 0.04, 0.02)
	label.position = position3
	label.rotation.y = yaw
	if billboard:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	return label

func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

func _mesh_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func _static_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
