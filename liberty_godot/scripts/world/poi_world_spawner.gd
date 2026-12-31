class_name PoiWorldSpawner
extends Node3D
## Locales de todo el corredor (city_poi_table.gd) con los mismos scripts que
## los del núcleo. Un temporizador monta de uno en uno los que quedan cerca del
## jugador y suelta los lejanos. El interior de un local está en su misma vertical,
## así que nunca se suelta con el jugador dentro. Va a cero: posición local = mundo.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const PoiTable := preload("res://scripts/world/city_poi_table.gd")
const StreetEconomy := preload("res://scripts/world/street_economy.gd")
const SCRIPTS := {
	"Store247": preload("res://scripts/world/store_247.gd"),
	"ModGarage": preload("res://scripts/world/mod_garage.gd"),
	"PayNSpray": preload("res://scripts/world/pay_n_spray.gd"),
	"PawnShop": preload("res://scripts/world/pawn_shop.gd"),
	"Safehouse": preload("res://scripts/world/safehouse.gd"),
}
## Distancias en planta. La holgura evita montar y soltar en el mismo sitio.
const MOUNT_RADIUS := 150.0
const RELEASE_RADIUS := 190.0
const REFRESH_SEC := 0.25
## A menos de un frente de fachada de un local ya montado sería el mismo sitio.
const DEDUPE_RADIUS := 8.0
## Lo que cada local recuerda al soltarse: sin esto, alejarse y volver rellenaría
## la caja, la chatarra y el cajero.
const MEMORY := {
	"Store247": [&"_sim_clock", &"_rob_cooldown_ends_sec", &"_robbery_index"],
	"PawnShop": [&"_crate_stock"],
	"Safehouse": [&"_stored_vehicle", &"_open"],
	"ATM": [&"health"],
}

var _entries: Array[Dictionary] = []


func _ready() -> void:
	for entry in PoiTable.entries():
		if not _taken(entry["position"]):
			_entries.append(entry)
	var timer := Timer.new()
	timer.wait_time = REFRESH_SEC
	timer.autostart = true
	timer.timeout.connect(LightFrame.run.bind(_on_timer))
	add_child(timer)


## ¿Hay ya un local del núcleo en ese sitio? Son los hermanos de este nodo.
func _taken(spot: Vector3) -> bool:
	for node in get_parent().get_children():
		if node != self and node is Node3D \
				and (node as Node3D).global_position.distance_to(spot) < DEDUPE_RADIUS:
			return true
	return false


func _on_timer() -> void:
	# El reloj de la caja lo avanza su 24/7: con el local suelto le toca a este nodo.
	for entry in _entries:
		if entry["node"] == null and entry["saved"].has(&"_sim_clock"):
			entry["saved"][&"_sim_clock"].tick(REFRESH_SEC)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player != null:
		refresh(player.global_position)


## Suelta los lejanos y monta el más cercano de los que faltan: uno por llamada
## para que el coste no caiga en un solo cuadro.
func refresh(origin: Vector3) -> void:
	var next: Dictionary = {}
	var best := MOUNT_RADIUS
	for entry in _entries:
		var gap: Vector3 = entry["position"] - origin
		var distance := Vector2(gap.x, gap.z).length()
		if entry["node"] != null:
			if distance > RELEASE_RADIUS:
				_release(entry)
		elif distance < best:
			best = distance
			next = entry
	if not next.is_empty():
		_mount(next)


func _mount(entry: Dictionary) -> void:
	var kind: String = entry["kind"]
	var at: Vector3 = entry["position"]
	var node := _create(kind)
	node.name = "%s_%d_%d" % [kind, roundi(at.x), roundi(at.z)]
	if node.has_method(&"setup"):
		node.call(&"setup", at)
	else:
		node.position = at
	add_child(node)
	entry["node"] = node
	node.add_to_group(&"map_markers")
	node.set_meta(&"map_color", PoiTable.COLORS[kind])
	node.set_meta(&"map_label", kind)
	if kind == "PayNSpray":
		# game_manager.gd solo pregunta al taller de la escena: este va por el hub.
		node.add_to_group(&"interactables")
	var saved: Dictionary = entry["saved"]
	if kind == "ATM":
		get_node(^"../StreetEconomy").adopt_atm(node)
		node.apply_damage(node.health - float(saved.get(&"health", node.health)))
		return
	for property: StringName in saved:
		node.set(property, saved[property])


func _create(kind: String) -> Node3D:
	match kind:
		"ATM":
			return StreetEconomy.CashMachine.new()
		"HotDogCart":
			return StreetEconomy.HotDogCart.new()
	return (SCRIPTS[kind] as GDScript).new()


func _release(entry: Dictionary) -> void:
	var node: Node3D = entry["node"]
	for property: StringName in MEMORY.get(entry["kind"], []):
		entry["saved"][property] = node.get(property)
	entry["node"] = null
	node.queue_free()
