extends Node3D
## Rebanada 7: instancia los módulos de expansión del corredor con sus anclas de mundo.
## Los demás locales de cada ciudad los monta de cerca poi_world_spawner.gd. Cada módulo construye su
## geometría procedural en _ready y expone una API determinista para las
## pruebas headless. Un módulo ausente se omite para no tumbar el resto.

const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const CURB := preload("res://scripts/corridor/corridor_map.gd").CURB

const MODULES := [
	["HarborWater", "res://scripts/world/harbor_water.gd", Vector3.ZERO],
	["GunStore", "res://scripts/shops/gun_store.gd", Vector3(-86.0, CURB, 5307.0)],
	["Safehouse", "res://scripts/world/safehouse.gd", Vector3(245.0, CURB, 5458.0)],
	["StreetEconomy", "res://scripts/world/street_economy.gd", Vector3.ZERO],
	["StreetRace", "res://scripts/world/street_race.gd", Vector3.ZERO],
	["WeatherSystem", "res://scripts/world/weather_system.gd", Vector3.ZERO],
	["CarRadio", "res://scripts/audio/car_radio_system.gd", Vector3.ZERO],
	["MayhemMode", "res://scripts/modes/mayhem_mode.gd", Vector3(-65.0, CURB, 5493.0)],
	["Store247", "res://scripts/world/store_247.gd", Vector3(50.0, CURB, 5508.2)],
	["ModGarage", "res://scripts/world/mod_garage.gd", Vector3(-50.0, CURB, 5491.8)],
	["LibertyDiner", "res://scripts/world/liberty_diner.gd", Vector3(50.0, CURB, -5158.2)],
	["PawnShop", "res://scripts/world/pawn_shop.gd", Vector3(50.0, CURB, -4158.2)],
	["Wardrobe", "res://scripts/world/wardrobe.gd", Vector3(-24.0, CURB, 5491.84)],
	# Llano al este de la carretera, junto al parador: la entrada mira a la calzada.
	["ChopYard", "res://scripts/world/chop_yard.gd", Vector3(38.0, 0.0, 730.0)],
	["StreetContracts", "res://scripts/world/contract_world_runtime.gd", Vector3.ZERO],
	["OuterPois", "res://scripts/world/poi_world_spawner.gd", Vector3.ZERO],
	["DistrictAtmosphere", "res://scripts/world/district_atmosphere_director.gd", Vector3.ZERO],
	["NpcStreetLife", "res://scripts/world/npc_street_life.gd", Vector3.ZERO],
	# Muro oriente del estacionamiento de la av. del centro de Juárez, 9.5 m adentro.
	["TriangleServiceDoor", "res://scripts/world/triangle_easter_egg.gd", Vector3(-151.32, CURB, -4168.0)],
	["ContactMissions", "res://scripts/world/contact_mission_director.gd", Vector3.ZERO],
]

## Locales con marca propia en el radar: color del punto en el minimapa.
const MARKERS := {
	"Store247": Color(0.2, 1.0, 0.45),
	"ModGarage": Color(0.3, 0.7, 1.0),
	"LibertyDiner": Color(1.0, 0.45, 0.3),
	"PawnShop": Color(1.0, 0.8, 0.25),
	"Wardrobe": Color(0.9, 0.4, 1.0),
	"ChopYard": Color(1.0, 0.58, 0.16),
}
## Nombre de la marca (meta "map_label"): se fija una vez al montar, no por frame.
const MARKER_LABELS := {
	"ChopYard": "Deshuesadero",
}


func _ready() -> void:
	BezierCarBody.prewarm()
	for spec in MODULES:
		_spawn(spec[0], spec[1], spec[2])
	_attach_parkour()
	var hub := Node3D.new()
	hub.name = "InteractHub"
	hub.set_script(load("res://scripts/world/interact_hub.gd"))
	add_child(hub)
	var npc := Node3D.new()
	npc.name = "NpcInteraction"
	npc.set_script(load("res://scripts/world/npc_interaction.gd"))
	add_child(npc)
	var slots := SaveSlotManager.new()
	slots.name = "SaveSlotManager"
	slots.add_to_group(&"save_slots")
	add_child(slots)
	# Solo con --bot-qa. Va después de los guardados porque los redirige.
	if not OS.get_cmdline_user_args().has("--bot-qa"):
		return
	var bot := Node.new()
	bot.name = "AutoPlaytesterBot"
	bot.set_script(load("res://tools/playtester/auto_playtester_bot.gd"))
	add_child(bot)


func _spawn(node_name: String, path: String, anchor: Vector3) -> Node3D:
	var script = load(path)
	if script == null:
		return null
	var node := Node3D.new()
	node.name = node_name
	node.set_script(script)
	if node.has_method("setup"):
		node.setup(anchor)
	add_child(node)
	# Los locales entrables llevan su punto de color en el radar.
	if MARKERS.has(node_name):
		node.add_to_group("map_markers")
		node.set_meta("map_color", MARKERS[node_name])
		node.set_meta("map_label", MARKER_LABELS.get(node_name, node_name))
	return node


## El parkour cuelga del jugador: modifica su velocidad, no su controlador.
func _attach_parkour() -> void:
	var player = get_tree().get_first_node_in_group("player")
	var script = load("res://scripts/player/parkour.gd")
	if player == null or script == null:
		return
	var parkour := Node3D.new()
	parkour.name = "Parkour"
	parkour.set_script(script)
	player.add_child(parkour)


## Acceso por nombre para pruebas y consola.
func module(node_name: String) -> Node:
	return get_node_or_null(node_name)
