extends Node3D
## Rebanada 7: instancia los módulos de expansión del distrito con sus anclas
## fijas. Cada módulo construye su geometría procedural en _ready y expone una
## API determinista para las pruebas headless. Un módulo ausente se omite para
## no tumbar el resto durante el desarrollo.

const MODULES := [
	["HarborWater", "res://scripts/world/harbor_water.gd", Vector3.ZERO],
	["ElevatedTrain", "res://scripts/world/elevated_train.gd", Vector3.ZERO],
	["Tunnel", "res://scripts/world/tunnel_reverb.gd", Vector3.ZERO],
	["GunStore", "res://scripts/shops/gun_store.gd", Vector3(106.0, 0.18, 25.0)],
	["Safehouse", "res://scripts/world/safehouse.gd", Vector3(-25.0, 0.18, 17.0)],
	["StreetEconomy", "res://scripts/world/street_economy.gd", Vector3.ZERO],
	["StreetRace", "res://scripts/world/street_race.gd", Vector3.ZERO],
	["WeatherSystem", "res://scripts/world/weather_system.gd", Vector3.ZERO],
	["MayhemMode", "res://scripts/modes/mayhem_mode.gd", Vector3(0.0, 0.18, 75.0)],
	["ClubTacon", "res://scripts/world/club_tacon.gd", Vector3(25.0, 0.18, -17.0)],
]


func _ready() -> void:
	for spec in MODULES:
		_spawn(spec[0], spec[1], spec[2])
	_attach_parkour()
	var hub := Node3D.new()
	hub.name = "InteractHub"
	hub.set_script(load("res://scripts/world/interact_hub.gd"))
	add_child(hub)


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
