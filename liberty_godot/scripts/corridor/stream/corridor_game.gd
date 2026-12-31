extends "res://scripts/game/game_manager.gd"
## GameManager del corredor. No monta los comercios de slice7_bootstrap: están anclados al
## mapa viejo y su economía aún no conoce los barrios nuevos. Conserva los nombres y rutas
## (Slice7World/InteractHub) que usan el gestor, la consola y el guardado.

const SYSTEMS: Dictionary[String, String] = {
	"PoliceEscalation": "res://scripts/police/police_escalation.gd",
	"EmergencyServices": "res://scripts/emergency/dispatcher.gd",
	"WitnessSystem": "res://scripts/pedestrian/witness_system.gd",
	"CrimeAcousticBridge": "res://scripts/police/crime_acoustic_bridge.gd",
}
const SHARED: Dictionary[String, String] = {
	"InteractHub": "res://scripts/world/interact_hub.gd",
	"NpcInteraction": "res://scripts/world/npc_interaction.gd",
}
const SaveSlots := preload("res://scripts/world/save_slot_manager.gd")


func _setup_systems() -> void:
	AiScheduler.install(get_tree())
	for system: String in SYSTEMS:
		_mount(self, system, SYSTEMS[system])
	var world := Node3D.new()
	world.name = "Slice7World"
	add_child(world)
	for system: String in SHARED:
		_mount(world, system, SHARED[system])
	var slots := SaveSlots.new()
	slots.name = "SaveSlotManager"
	slots.add_to_group(&"save_slots")
	world.add_child(slots)
	_mount(player, "Parkour", "res://scripts/player/parkour.gd")


func _mount(parent: Node, title: String, path: String) -> void:
	var node := Node3D.new()
	node.name = title
	node.set_script(load(path))
	parent.add_child(node)
