extends Node3D
## Registra en el ciclo día/noche las lentes emisivas del sedán (faros y
## pilotos) para que brillen de noche y apenas cuesten de día. Los materiales
## viven en sedan.tscn y los comparten todas las instancias, así que se
## registran una sola vez. Sin autoload DayNight (herramientas de prueba)
## las lentes conservan la emisión definida en la escena y no se falla.

const NIGHT_ENERGY := 2.8

## Identificadores de los materiales ya registrados en DayNight.
static var _registered: Dictionary = {}


func _ready() -> void:
	var day_night := get_node_or_null("/root/DayNight")
	if day_night == null or not day_night.has_method("register_emissive"):
		return
	for material in _emissive_materials():
		var id := material.get_instance_id()
		if _registered.has(id):
			continue
		_registered[id] = true
		# Primera ola: con los haces, que siguen a phase_changed.
		day_night.call("register_emissive", material, NIGHT_ENERGY, 0)


## Materiales emisivos de las mallas hijas (lentes de faros y pilotos).
func _emissive_materials() -> Array[StandardMaterial3D]:
	var materials: Array[StandardMaterial3D] = []
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var material := mesh.get_active_material(0) as StandardMaterial3D
		if material == null or not material.emission_enabled:
			continue
		if not materials.has(material):
			materials.append(material)
	return materials
