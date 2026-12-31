extends Node3D
## Cama del piso franco, montada en la cochera lateral junto a la pared del
## edificio. Al acercarse, el HUD invita a dormir. Al pulsar E el ciclo avanza
## seis horas, el jugador recupera la salud y pierde las estrellas de búsqueda.
## Junto a ella se elige ranura (F5), se guarda al dormir (E) y se carga (F9).
## Solo usa BoxMesh y materiales PBR: sin partículas ni luces propias.

const SaveSession := preload("res://scripts/world/save_session.gd")
const PROMPT_RANGE := 2.4
const OLD_MAP := "partida del mapa anterior"
const ADVANCE_SECONDS := 120.0
const REST_MESSAGE := "Piso franco: 6 horas de descanso, salud al 100 % y sin reporte policial"

const SHEET_COLOR := Color(0.86, 0.87, 0.90)
const BLANKET_COLOR := Color(0.26, 0.34, 0.46)

var _built := false
var _slot := -1  # ranura elegida con F5, -1 = la de la partida
var _metal: StandardMaterial3D
var _wood: StandardMaterial3D
var _sheet: StandardMaterial3D
var _blanket: StandardMaterial3D


func _enter_tree() -> void:
	add_to_group("interactables")


func _ready() -> void:
	_build()


## "" si el jugador está lejos. Si no, invita a descansar en la cama.
func get_prompt(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null or not (actor is Node3D):
		return ""
	var offset: Vector3 = actor.global_position - global_position
	offset.y = 0.0
	if offset.length() <= PROMPT_RANGE:
		return _slot_prompt()
	return ""


func _slot_prompt() -> String:
	var slots := SaveSession.manager(self)
	if slots == null:
		return "E — Dormir hasta la mañana"
	var number := chosen_slot() + 1
	if _slot < 0 and not slots.bound:
		return "E — Dormir sin guardar · F5 elegir ranura · F9 cargar ranura %d" % number
	return "E — Dormir y guardar en ranura %d · F5 otra ranura · F9 cargar" % number


func chosen_slot() -> int:
	return _slot if _slot >= 0 else SaveSession.manager(self).active_slot


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or GlobalSignals.is_ui_blocking():
		return
	if event.physical_keycode != KEY_F5 and event.physical_keycode != KEY_F9:
		return
	var driving := get_tree().get_first_node_in_group(&"player_vehicle") != null
	if driving or get_prompt() == "" or SaveSession.manager(self) == null:
		return
	var text := next_slot() if event.physical_keycode == KEY_F5 else load_chosen()
	var game := get_node_or_null(^"../../..")
	if game != null and game.has_method(&"_notify"):
		game.call(&"_notify", text)


## Pasa a la ranura siguiente y cuenta qué hay dentro antes de pisarla.
func next_slot() -> String:
	_slot = (chosen_slot() + 1) % SaveSlotSerializer.MAX_SLOTS
	var info := SaveSession.manager(self).list_slot_summaries()[_slot]
	if info.get("error", "") == "old_map":
		return "Ranura %d: %s (dormir la aparta y guarda aquí)" % [_slot + 1, OLD_MAP]
	if not info["occupied"]:
		return "Ranura %d: vacía" % (_slot + 1)
	return "Ranura %d: %s, $%d (dormir la sobrescribe)" % [_slot + 1, info["district"], info["cash"]]


func load_chosen() -> String:
	var slot := chosen_slot()
	if not SaveSession.load_from(self, slot):
		if SaveSession.manager(self).last_error == "old_map":
			return "Ranura %d: %s. No se puede cargar, el archivo queda intacto" % [slot + 1, OLD_MAP]
		return "Ranura %d: no hay partida que cargar" % (slot + 1)
	_slot = -1
	return "Partida de la ranura %d cargada" % (slot + 1)


## Entrada genérica usada por el hub de interacción.
func interact(player = null) -> String:
	var text := rest(player)
	var slots := SaveSession.manager(self)
	if slots == null or (_slot < 0 and not slots.bound):
		return text
	var slot := chosen_slot()
	if not SaveSession.save_to(self, slot):
		return "Has dormido, pero no se pudo guardar en la ranura %d" % (slot + 1)
	_slot = -1
	return "%s · Guardado en ranura %d" % [text, slot + 1]


## Descansa seis horas: cura al jugador, adelanta el ciclo y limpia las
## estrellas. Devuelve el mensaje que muestra el HUD.
func rest(player) -> String:
	var actor = _resolve_player(player)
	if actor != null and actor.has_method("heal"):
		actor.heal(100.0)
	DayNight.set_time(DayNight.time_of_day + ADVANCE_SECONDS)
	WantedManager.set_stars(0)
	return REST_MESSAGE


func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(node):
			return node
	return null


func _build() -> void:
	if _built:
		return
	_built = true
	_metal = PbrMaterials.metal()
	_wood = PbrMaterials.wood()
	_sheet = _material(SHEET_COLOR, 0.9, 0.0)
	_blanket = _material(BLANKET_COLOR, 0.95, 0.0)
	# Somier bajo, colchón, almohada y manta. El cabecero va contra la pared.
	_box("BedFrame", Vector3(0.92, 0.30, 2.0), Vector3(0.0, 0.15, 0.0), _metal)
	_box("Mattress", Vector3(0.84, 0.20, 1.92), Vector3(0.0, 0.40, 0.0), _sheet)
	_box("Pillow", Vector3(0.62, 0.13, 0.34), Vector3(0.0, 0.55, -0.74), _sheet)
	_box("Blanket", Vector3(0.86, 0.06, 1.05), Vector3(0.0, 0.52, 0.40), _blanket)
	_box("Headboard", Vector3(0.96, 0.72, 0.08), Vector3(0.0, 0.36, -1.02), _wood)
	_box("Footboard", Vector3(0.96, 0.30, 0.06), Vector3(0.0, 0.15, 1.01), _wood)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _box(box_name: String, size: Vector3, at: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	add_child(instance)
	return instance
