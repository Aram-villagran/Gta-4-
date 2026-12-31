extends "res://scripts/game/game_manager.gd"
## GameManager del corredor: monta la policía, las emergencias y los módulos de la ciudad
## (slice7_bootstrap.gd, que debe llamarse Slice7World para la consola y el guardado).

const TinyCull := preload("res://scripts/core/tiny_cull.gd")
const SYSTEMS: Dictionary[String, String] = {
	"PoliceEscalation": "res://scripts/police/police_escalation.gd",
	"EmergencyServices": "res://scripts/emergency/dispatcher.gd",
	"WitnessSystem": "res://scripts/pedestrian/witness_system.gd",
	"CrimeAcousticBridge": "res://scripts/police/crime_acoustic_bridge.gd",
	"Slice7World": "res://scripts/world/slice7_bootstrap.gd",
}


func _setup_systems() -> void:
	AiScheduler.install(get_tree())
	for system: String in SYSTEMS:
		_mount(system, SYSTEMS[system])
	# Los módulos y la reserva de actores terminan de montarse en los primeros cuadros.
	get_tree().create_timer(1.0).timeout.connect(_cull_tiny)


func _cull_tiny() -> void:
	TinyCull.apply(get_tree().root)


func _mount(title: String, path: String) -> void:
	var node := Node3D.new()
	node.name = title
	node.set_script(load(path))
	add_child(node)
