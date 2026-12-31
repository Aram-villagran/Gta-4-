extends RefCounted
## Props de una celda: un MultiMesh por tipo, dibujado directo con RenderingServer.
## Cerca usa la malla completa y proyecta sombra; lejos la malla media sin sombra.

const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")

enum Level { HIDDEN, MID, NEAR }

const SHADOW_REACH := 90.0
const REACH := 300.0

var _instances: Array[RID] = []
var _multis: Array[RID] = []
var _near: Array[RID] = []
var _mid: Array[RID] = []
var _level := Level.HIDDEN


func _init(cell: CellData, world: WorldData, scenario: RID) -> void:
	var material := WorldMaterial.shared().get_rid()
	for prop: StringName in cell.props:
		var buffer := cell.props[prop]
		var multi := RenderingServer.multimesh_create()
		RenderingServer.multimesh_allocate_data(multi, buffer.size() / 12, RenderingServer.MULTIMESH_TRANSFORM_3D)
		RenderingServer.multimesh_set_mesh(multi, world.prop_near[prop].get_rid())
		RenderingServer.multimesh_set_buffer(multi, buffer)
		var instance := RenderingServer.instance_create2(multi, scenario)
		RenderingServer.instance_geometry_set_material_override(instance, material)
		RenderingServer.instance_set_visible(instance, false)
		_multis.append(multi)
		_instances.append(instance)
		_near.append(world.prop_near[prop].get_rid())
		_mid.append(world.prop_mid[prop].get_rid())


func update(distance: float) -> void:
	var level := Level.HIDDEN if distance > REACH else (Level.MID if distance > SHADOW_REACH else Level.NEAR)
	if level == _level:
		return
	_level = level
	var near := level == Level.NEAR
	for i in _instances.size():
		RenderingServer.instance_set_visible(_instances[i], level != Level.HIDDEN)
		if level != Level.HIDDEN:
			RenderingServer.multimesh_set_mesh(_multis[i], _near[i] if near else _mid[i])
			RenderingServer.instance_geometry_set_cast_shadows_setting(_instances[i],
				RenderingServer.SHADOW_CASTING_SETTING_ON if near else RenderingServer.SHADOW_CASTING_SETTING_OFF)


func free_all() -> void:
	for rid in _instances + _multis:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_multis.clear()
