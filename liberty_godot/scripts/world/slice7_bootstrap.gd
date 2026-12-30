extends Node3D
## Rebanada 7: instancia los módulos de expansión del distrito con sus anclas
## (los locales de fachada, ajustados a su solar). Cada módulo construye su
## geometría procedural en _ready y expone una API determinista para las
## pruebas headless. Un módulo ausente se omite para no tumbar el resto.

const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const RenderOpt := preload("res://scripts/world/render_optimizer.gd")
const TransitShelters := preload("res://scripts/world/transit_shelters.gd")
const HarborBoardwalk := preload("res://scripts/world/harbor_boardwalk.gd")
const StreetProps := preload("res://scripts/world/street_props.gd")
const RooftopDetails := preload("res://scripts/world/rooftop_details.gd")
const NeonSigns := preload("res://scripts/world/street_neon_signs.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
## Módulos de geometría fija que RenderOptimizer funde en MultiMesh (los vagones
## y la superficie del agua quedan protegidos por el propio optimizador). Las
## plazas y la fiesta llevan script: se optimiza su raíz (o su layout) aparte.
const OPTIMIZED := ["HarborWater", "ElevatedTrain", "MarketPlaza", "FountainPlaza",
	"CheckpointPlaza", "PoolParty"]

const MODULES := [
	["HarborWater", "res://scripts/world/harbor_water.gd", Vector3.ZERO],
	["ElevatedTrain", "res://scripts/world/elevated_train.gd", Vector3.ZERO],
	["Tunnel", "res://scripts/world/tunnel_reverb.gd", Vector3.ZERO],
	["GunStore", "res://scripts/shops/gun_store.gd", Vector3(109.0, 0.18, 8.0)],
	["Safehouse", "res://scripts/world/safehouse.gd", Vector3(-84.0, 0.18, 61.5)],
	["StreetEconomy", "res://scripts/world/street_economy.gd", Vector3.ZERO],
	["StreetRace", "res://scripts/world/street_race.gd", Vector3.ZERO],
	["WeatherSystem", "res://scripts/world/weather_system.gd", Vector3.ZERO],
	["CarRadio", "res://scripts/audio/car_radio_system.gd", Vector3.ZERO],
	["MayhemMode", "res://scripts/modes/mayhem_mode.gd", Vector3(0.0, 0.18, 75.0)],
	["ClubTacon", "res://scripts/world/club_tacon.gd", Vector3(25.0, 0.18, -17.0)],
	["Store247", "res://scripts/world/store_247.gd", Vector3(-75.0, 0.18, 17.0)],
	["ModGarage", "res://scripts/world/mod_garage.gd", Vector3(75.0, 0.18, -17.0)],
	["LibertyDiner", "res://scripts/world/liberty_diner.gd", Vector3(-25.0, 0.18, 67.0)],
	["PawnShop", "res://scripts/world/pawn_shop.gd", Vector3(75.0, 0.18, 67.0)],
	["Wardrobe", "res://scripts/world/wardrobe.gd", Vector3(-12.0, 0.18, 17.0)],
	# Patio libre al suroeste de la manzana (0, 6), en Industrial: entrada por el oeste.
	["ChopYard", "res://scripts/world/chop_yard.gd", Vector3(-85.0, 0.18, 258.0)],
	["MarketPlaza", "res://scripts/world/urban_market_plaza.gd", Vector3(-31.0, 0.18, -42.0)],
	["FountainPlaza", "res://scripts/world/urban_fountain_plaza.gd", Vector3(19.0, 0.18, 58.0)],
	["CheckpointPlaza", "res://scripts/world/urban_checkpoint_plaza.gd", Vector3(83.5, 0.18, -56.5)],
	["PoolParty", "res://scripts/world/pool_party_zone.gd", Vector3(312.0, 0.4, 0.0)],
	["StreetContracts", "res://scripts/world/contract_world_runtime.gd", Vector3.ZERO],
	["OuterPois", "res://scripts/world/poi_world_spawner.gd", Vector3.ZERO],
	["DistrictAtmosphere", "res://scripts/world/district_atmosphere_director.gd", Vector3.ZERO],
	["BuildingDetails", "res://scripts/world/building_detail_composer.gd", Vector3.ZERO],
	["NpcStreetLife", "res://scripts/world/npc_street_life.gd", Vector3.ZERO],
	["ContactMissions", "res://scripts/world/contact_mission_director.gd", Vector3.ZERO],
]

## Ajuste de los locales a la fachada real de su solar: [contacto, alcance]
## (ver FacadeAnchors.snap). El 24/7 y el taller miran al edificio, con el
## umbral detrás del ancla (1,6 m + medio fondo de 3,4 m). El diner y la casa de
## empeño miran a la calle con media fachada (0,6 m) de contacto y su losa
## (1,4 m + medio fondo de 2,8 m) de alcance. El vestuario apoya su plinto
## (0,66 m) y su losa (1,0 m + medio fondo de 2,2 m). El club va a su entrada.
const THRESHOLD_REACH := 1.6 + 3.4 * 0.5
const HALF_FACADE := 0.6 * 0.5
const FRONT_SLAB_REACH := 1.4 + 2.8 * 0.5
const WARDROBE_HALF := 0.66 * 0.5
const WARDROBE_REACH := 1.0 + 2.2 * 0.5
const FACADE_FIT := {
	"Store247": Vector2(THRESHOLD_REACH, HALF_FACADE),
	"ModGarage": Vector2(THRESHOLD_REACH, HALF_FACADE),
	"LibertyDiner": Vector2(HALF_FACADE, FRONT_SLAB_REACH),
	"PawnShop": Vector2(HALF_FACADE, FRONT_SLAB_REACH),
	"Wardrobe": Vector2(WARDROBE_HALF, WARDROBE_REACH),
}
const CLUB_MODULE := "ClubTacon"

## Locales con marca propia en el radar: color del punto en el minimapa.
const MARKERS := {
	"Store247": Color(0.2, 1.0, 0.45),
	"ModGarage": Color(0.3, 0.7, 1.0),
	"LibertyDiner": Color(1.0, 0.45, 0.3),
	"PawnShop": Color(1.0, 0.8, 0.25),
	"Wardrobe": Color(0.9, 0.4, 1.0),
	"ChopYard": Color(1.0, 0.58, 0.16),
	"MarketPlaza": Color(1.0, 0.62, 0.2),
	"FountainPlaza": Color(0.35, 0.75, 1.0),
	"CheckpointPlaza": Color(0.95, 0.3, 0.35),
	"PoolParty": Color(0.25, 0.9, 0.95),
}
## Nombre de la marca (meta "map_label"): se fija una vez al montar, no por frame.
const MARKER_LABELS := {
	"ChopYard": "Deshuesadero",
	"MarketPlaza": "Mercado Norte",
	"FountainPlaza": "Plaza Sur",
	"CheckpointPlaza": "Retén Noreste",
	"PoolParty": "Pool Party SFW",
}


func _ready() -> void:
	BezierCarBody.prewarm()
	# load y no preload: usa GlobalSignals, que aún no existe al compilar los tests.
	load("res://scripts/combat/explosion.gd").prewarm(self)
	for spec in MODULES:
		_spawn(spec[0], spec[1], spec[2])
	_attach_parkour()
	TransitShelters.build(self)
	HarborBoardwalk.build(self)
	StreetProps.build(self)
	RooftopDetails.build(self)
	RenderOpt.optimize_world(get_node(^"RooftopDetails"), {"small_size": 0.0})
	NeonSigns.build(self)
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
	# Apagado salvo con --bot-qa. Va después de los guardados porque los redirige.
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
		node.setup(anchor_for(node_name, anchor))
	add_child(node)
	if node_name in OPTIMIZED:
		RenderOpt.optimize_world(node.layout() if node.has_method(&"layout") else node)
	# Los locales entrables llevan su punto de color en el radar.
	if MARKERS.has(node_name):
		node.add_to_group("map_markers")
		node.set_meta("map_color", MARKERS[node_name])
		node.set_meta("map_label", MARKER_LABELS.get(node_name, node_name))
	return node


## Ancla final de un módulo: los locales de fachada se apoyan en la cara real
## de su solar (BuildingVarietySolver) y el club, en la entrada de su muro.
static func anchor_for(node_name: String, anchor: Vector3) -> Vector3:
	if node_name == CLUB_MODULE:
		return FacadeAnchors.club_entrance()
	if FACADE_FIT.has(node_name):
		var fit: Vector2 = FACADE_FIT[node_name]
		return FacadeAnchors.snap(anchor, fit.x, fit.y)
	return anchor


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
