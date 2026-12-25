extends StaticBody3D
## Punto de contratos: quiosco de acera con un rótulo luminoso y marca en el
## radar. Guarda la oferta que le pone contract_world_runtime.gd. Se acepta a pie
## con E y, con un contrato en curso, sirve para abandonarlo.

const NpcInteraction := preload("res://scripts/world/npc_interaction.gd")
const Props := preload("res://scripts/world/street_race_props.gd")

const RANGE_SQ := 3.0 * 3.0
const MAP_COLOR := Color(0.75, 1.0, 0.3)
## Margen tras aceptar: una segunda E seguida no abandona el contrato.
const QUIT_AFTER_S := 1.0
const PROMPT_QUIT := "E — Abandonar el contrato en curso"

var runtime = null
var offer: Dictionary = {}
var prompt := ""


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group(&"interactables")
	add_to_group(&"map_markers")
	set_meta(&"map_color", MAP_COLOR)
	set_meta(&"map_label", "Contratos")
	Props.add_box(self, "Cabin", Vector3(0.9, 2.1, 0.6), Vector3(0.0, 1.05, 0.0), PbrMaterials.metal())
	Props.add_box(self, "Screen", Vector3(0.6, 0.8, 0.04), Vector3(0.0, 1.35, 0.32),
		Props.neon_material(MAP_COLOR, 1.8))
	Props.add_label(self, "CONTRATOS", Vector3(0.0, 2.5, 0.0), 32, MAP_COLOR)
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 2.1, 0.6)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 1.05
	add_child(shape)


func get_prompt(player) -> String:
	if not NpcInteraction.player_free(player) \
			or player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	if not runtime.is_busy():
		return prompt
	var session = runtime.director
	return PROMPT_QUIT if session.par_time_s - session.remaining_time_s >= QUIT_AFTER_S else ""


func interact(player) -> String:
	if get_prompt(player) == "":
		return ""
	return runtime.abandon() if runtime.is_busy() else runtime.start(offer)
