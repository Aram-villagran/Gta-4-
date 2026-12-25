extends Node3D
## Contacto fijo en la banqueta: figura de peatón del barrio, nombre flotante, marca
## en el minimapa y aviso del hub (grupo "interactables"). Sin física ni lógica:
## lo que ofrece y lo que pasa al pulsar E lo decide el director de encargos.

const RigVisual := preload("res://scripts/visual/character_rig_visual.gd")
const NpcInteraction := preload("res://scripts/world/npc_interaction.gd")
const Outfit := preload("res://scripts/world/contact_outfit.gd")
const Solver := preload("res://scripts/world/contact_arc_solver.gd")

const TALK_RANGE := 3.0
## Desde el coche se habla de más lejos: el patio no deja arrimarse tanto.
const CAR_RANGE := 7.0
const MAX_RISE := 3.0

var id: StringName = &""
## Aviso ya redactado por el director mientras el arco sigue abierto.
var offer := ""
var _perks: RefCounted = null
var _director: Node = null


func setup(contact_id: StringName, director: Node, perks: RefCounted) -> void:
	id = contact_id
	_director = director
	_perks = perks
	name = String(contact_id).capitalize()


func _ready() -> void:
	var info: Dictionary = Solver.CONTACTS[id]
	add_to_group(&"interactables")
	add_to_group(&"map_markers")
	set_meta(&"map_color", info["color"])
	set_meta(&"map_label", info["name"])
	# El rig nace con la cápsula centrada en su origen: los pies van en FOOT_Y.
	global_position = Solver.yard(id, Solver.STAND) - Vector3.UP * NpcAppearance.FOOT_Y
	rotation.y = PI * 0.75
	_build_figure(int(info["seed"]))
	_build_name(info)


## Mismo montaje que los figurantes de las plazas: entra un momento en el grupo
## de peatones para tomar sus materiales compartidos y sale, porque no pasea ni
## conversa. Encima, su ropa de calle.
func _build_figure(seed_id: int) -> void:
	set_meta(&"npc_seed", seed_id)
	add_to_group(&"pedestrians")
	var visual: Node3D = RigVisual.new()
	visual.name = "Visual"
	add_child(visual)
	remove_from_group(&"pedestrians")
	NpcAppearance.apply(self)
	Outfit.dress(visual.get_node(^"Model"), id)


func _build_name(info: Dictionary) -> void:
	var label := Label3D.new()
	label.text = "%s\n%s" % [info["name"], info["job"]]
	label.font_size = 48
	label.pixel_size = 0.005
	label.outline_size = 12
	label.modulate = info["color"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 1.45
	add_child(label)


func get_prompt(player = null) -> String:
	if not is_instance_valid(player):
		return ""
	var car = _director.player_car()
	var gap: Vector3 = player.global_position - global_position
	var reach := TALK_RANGE if car == null else CAR_RANGE
	if absf(gap.y) > MAX_RISE or gap.x * gap.x + gap.z * gap.z > reach * reach:
		return ""
	if car == null and not NpcInteraction.player_free(player):
		return ""
	if car != null and id != &"mecanico":
		return ""
	if _director.arc_closed(id):
		return _perks.prompt(id, player, car)
	return offer if car == null else ""


func interact(player = null) -> String:
	if get_prompt(player) != "":
		_director.talk(id, player)
	return ""


## Desde el coche solo hay aviso cuando Nacho tiene una mejora que instalar.
func requires_vehicle() -> bool:
	return _director.player_car() != null
