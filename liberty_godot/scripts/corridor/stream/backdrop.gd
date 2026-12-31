extends RefCounted
## Lo que se dibuja siempre: horizonte en un solo lote, sierras lejanas y láminas de agua.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")
const SKYLINE := preload("res://shaders/world/corridor_skyline.gdshader")
const WATER := preload("res://shaders/world/corridor_water.gdshader")
const NIGHT := &"night"
const WETNESS := &"wetness"
## Desde la carretera y las otras ciudades ya no se distinguen casas.
const TAPETE_VISIBLE := 2400.0

var _skyline := ShaderMaterial.new()
var _night := -1.0
var _wetness := -1.0


func _init(parent: Node3D, world: WorldData) -> void:
	var shared := WorldMaterial.shared()
	_skyline.shader = SKYLINE
	for key: StringName in [&"albedo_rough", &"normal_ao"]:
		_skyline.set_shader_parameter(key, shared.get_shader_parameter(key))
	_add(parent, "Horizonte", world.skyline, _skyline)
	_add(parent, "Sierras", world.far, shared)
	for i in world.tapete.size():
		_add(parent, "Tapete%d" % i, world.tapete[i], shared).visibility_range_end = TAPETE_VISIBLE
	var water := ShaderMaterial.new()
	water.shader = WATER
	for i in Map.WATER_RECT.size():
		var rect: Rect2 = Map.WATER_RECT[i]
		var plane := PlaneMesh.new()
		plane.size = rect.size
		var c := rect.get_center()
		_add(parent, "Agua%d" % i, plane, water).position = Vector3(c.x, Map.WATER_LEVEL[i], c.y)


func _add(parent: Node3D, title: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## El ciclo de día solo conoce el material compartido: aquí se copia al del horizonte.
func sync() -> void:
	var night: Variant = WorldMaterial.shared().get_shader_parameter(NIGHT)
	var wetness: Variant = WorldMaterial.shared().get_shader_parameter(WETNESS)
	if night != null and night != _night:
		_night = night
		_skyline.set_shader_parameter(NIGHT, night)
	if wetness != null and wetness != _wetness:
		_wetness = wetness
		_skyline.set_shader_parameter(WETNESS, wetness)


func free_all() -> void:
	_skyline = null
