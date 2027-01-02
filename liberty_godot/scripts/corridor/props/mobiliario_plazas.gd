extends Node3D
## Mobiliario ligero de Plaza de Armas, El Palomar y el centro de El Paso en un solo
## MultiMeshInstance3D por tipo: malla compartida y sin cuerpos físicos extra.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Catalog := preload("res://scripts/corridor/props/catalogo.gd")
const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const Armas := preload("res://scripts/corridor/pieces/plaza_armas.gd")
const Palomar := preload("res://scripts/corridor/pieces/palomar.gd")
const Plazas := preload("res://scripts/corridor/ground/ep_plazas.gd")

const FLOOR_PLAZA := 0.17
const BED_TOP := Map.CURB + 0.32


func _ready() -> void:
	var spots: Dictionary[StringName, PackedFloat32Array] = {}
	_collect(spots, Armas.furniture(), Map.SITES[&"plaza_armas"][0], FLOOR_PLAZA)
	_collect(spots, Palomar.furniture(), Map.SITES[&"palomar"][0], FLOOR_PLAZA)
	_collect(spots, Plazas.furniture(), Vector3.ZERO, Map.CURB, {&"gobernadora": BED_TOP})
	for prop: StringName in spots:
		_build(prop, spots[prop])


## Junta las anclas locales o de mundo en tramos x, y, z, giro.
func _collect(out: Dictionary[StringName, PackedFloat32Array], source: Dictionary,
		origin: Vector3, base_y: float, raised: Dictionary = {}) -> void:
	for prop: StringName in source:
		var raw: PackedFloat32Array = source[prop]
		var list: PackedFloat32Array = out.get(prop, PackedFloat32Array())
		var y: float = raised.get(prop, base_y)
		for i: int in range(0, raw.size(), 3):
			var p := origin + Vector3(raw[i], y, raw[i + 1])
			list.append_array([p.x, p.y, p.z, raw[i + 2]])
		out[prop] = list


## Crea un MultiMeshInstance3D compartido por tipo de prop con su malla y transformaciones.
func _build(prop: StringName, buffer: PackedFloat32Array) -> void:
	var forge := Forge.new()
	Catalog.build(forge, prop, 0)
	var mesh := forge.commit()
	if mesh.get_surface_count() == 0:
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = buffer.size() / 4
	for i: int in multi.instance_count:
		var base := i * 4
		var basis := Basis(Vector3.UP, buffer[base + 3])
		multi.set_instance_transform(i, Transform3D(basis, Vector3(buffer[base], buffer[base + 1], buffer[base + 2])))
	var node := MultiMeshInstance3D.new()
	node.name = "Mobiliario_" + String(prop)
	node.multimesh = multi
	node.material_override = WorldMaterial.shared()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
