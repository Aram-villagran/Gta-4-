extends Node3D
## Tienda de armas procedural: local abierto con mostrador de madera, seis
## puestos etiquetados y una luz interior cálida. El ancla de `setup` es el
## centro de la fachada a la altura de la acera; el local se extiende hacia +X
## y atiende al jugador desde el oeste (-X). El chaleco se rechaza sin cobro si
## el jugador ya lleva el máximo; el resto de compras siempre aplican su efecto.
## No guarda referencias a nodos hijos: no hay estado persistente por compra.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const GunStoreBuilder := preload("res://scripts/shops/gun_store_builder.gd")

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
	GunStoreBuilder.build_store(self, STORE_DEPTH, STORE_WIDTH, STORE_HEIGHT,
		STATION_SPACING, STATION_X, STATION_ORDER, LABELS, PRICES, _station_z)
