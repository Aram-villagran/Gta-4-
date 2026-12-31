extends RefCounted
## Props de una celda: dos MultiMesh por tipo, dibujados directo con RenderingServer.
## Cerca usa la malla completa y proyecta sombra, lejos la malla media sin sombra.
## Son dos porque cambiarle la malla a uno solo relee su búfer de la GPU y da un tirón.

const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")

enum Level { HIDDEN, MID, NEAR }

const SHADOW_REACH := 90.0
const REACH := 300.0

var _instances: Array[RID] = []
var _near: Array[RID] = []
var _mid: Array[RID] = []
var _level := Level.HIDDEN


func _init(cell: CellData, world: WorldData, scenario: RID) -> void:
	var material := WorldMaterial.shared().get_rid()
	for prop: StringName in cell.props:
		var buffer := cell.props[prop]
		_near.append(_multimesh(world.prop_near[prop], buffer))
		_mid.append(_multimesh(world.prop_mid[prop], buffer))
		var instance := RenderingServer.instance_create2(_near[-1], scenario)
		RenderingServer.instance_geometry_set_material_override(instance, material)
		RenderingServer.instance_set_visible(instance, false)
		_instances.append(instance)


func _multimesh(mesh: ArrayMesh, buffer: PackedFloat32Array) -> RID:
	var out := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(out, buffer.size() / 12, RenderingServer.MULTIMESH_TRANSFORM_3D)
	RenderingServer.multimesh_set_mesh(out, mesh.get_rid())
	RenderingServer.multimesh_set_buffer(out, buffer)
	return out


func update(distance: float) -> void:
	var level := Level.HIDDEN if distance > REACH else (Level.MID if distance > SHADOW_REACH else Level.NEAR)
	if level == _level:
		return
	_level = level
	var near := level == Level.NEAR
	for i in _instances.size():
		RenderingServer.instance_set_visible(_instances[i], level != Level.HIDDEN)
		if level != Level.HIDDEN:
			RenderingServer.instance_set_base(_instances[i], _near[i] if near else _mid[i])
			RenderingServer.instance_geometry_set_cast_shadows_setting(_instances[i],
				RenderingServer.SHADOW_CASTING_SETTING_ON if near else RenderingServer.SHADOW_CASTING_SETTING_OFF)


func free_all() -> void:
	for rid in _instances + _near + _mid:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_near.clear()
	_mid.clear()
