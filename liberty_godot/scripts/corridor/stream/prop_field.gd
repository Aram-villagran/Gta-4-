extends RefCounted
## Props de una celda: dos MultiMesh por tipo, dibujados directo con RenderingServer.
## Cerca se ve la malla completa y proyecta sombra la media, lejos solo la media sin sombra.
## Son dos porque cambiarle la malla a uno solo relee su búfer de la GPU y da un tirón.

const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")

enum Level { HIDDEN, MID, NEAR }

const SHADOW_REACH := 60.0
const REACH := 300.0
## Mobiliario de banqueta: más allá mide un par de píxeles.
const SMALL_REACH := 150.0
const SMALL: Array[StringName] = [&"banca", &"bote", &"hidrante_us", &"buzon", &"senal_alto", &"senal_stop"]

var _instances: Array[RID] = []
var _near: Array[RID] = []
var _mid: Array[RID] = []
var _shadows: Array[RID] = []
var _small := PackedByteArray()
var _level := Level.HIDDEN
var _small_level := Level.HIDDEN


func _init(cell: CellData, world: WorldData, scenario: RID) -> void:
	var material := WorldMaterial.shared().get_rid()
	for prop: StringName in cell.props:
		var buffer := cell.props[prop]
		_near.append(_multimesh(world.prop_near[prop], buffer))
		_mid.append(_multimesh(world.prop_mid[prop], buffer))
		_small.append(int(prop in SMALL))
		_instances.append(_instance(_mid[-1], scenario, material, RenderingServer.SHADOW_CASTING_SETTING_OFF))
		_shadows.append(_instance(_mid[-1], scenario, material, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY))


func _instance(base: RID, scenario: RID, material: RID, shadow: RenderingServer.ShadowCastingSetting) -> RID:
	var out := RenderingServer.instance_create2(base, scenario)
	RenderingServer.instance_geometry_set_material_override(out, material)
	RenderingServer.instance_geometry_set_cast_shadows_setting(out, shadow)
	RenderingServer.instance_set_visible(out, false)
	return out


func _multimesh(mesh: ArrayMesh, buffer: PackedFloat32Array) -> RID:
	var out := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(out, buffer.size() / 12, RenderingServer.MULTIMESH_TRANSFORM_3D)
	RenderingServer.multimesh_set_mesh(out, mesh.get_rid())
	RenderingServer.multimesh_set_buffer(out, buffer)
	return out


func update(distance: float) -> void:
	var level := _level_for(distance, REACH)
	var small := _level_for(distance, SMALL_REACH)
	if level == _level and small == _small_level:
		return
	for i in _instances.size():
		var now := small if _small[i] else level
		if now != (_small_level if _small[i] else _level):
			_apply(i, now)
	_level = level
	_small_level = small


func _level_for(distance: float, reach: float) -> Level:
	return Level.HIDDEN if distance > reach else (Level.MID if distance > SHADOW_REACH else Level.NEAR)


func _apply(i: int, level: Level) -> void:
	var near := level == Level.NEAR
	RenderingServer.instance_set_visible(_instances[i], level != Level.HIDDEN)
	RenderingServer.instance_set_visible(_shadows[i], near)
	if level != Level.HIDDEN:
		RenderingServer.instance_set_base(_instances[i], _near[i] if near else _mid[i])


func free_all() -> void:
	for rid in _instances + _shadows + _near + _mid:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_shadows.clear()
	_near.clear()
	_mid.clear()
