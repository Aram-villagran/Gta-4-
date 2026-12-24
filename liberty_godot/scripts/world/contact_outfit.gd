extends RefCounted
## Ropa de calle de los contactos. Los cuerpos de assets solo traen ropa interior
## pintada, así que las prendas se cortan de la propia malla por huesos, se separan
## de la piel y se cuelgan del mismo esqueleto: siguen la animación sin nada por
## frame. Se arma una vez por contacto, al montar el distrito.

enum Part { SKIN, TOP, BOTTOM, SHOES }

## Hueso (por el principio de su nombre) y prenda que lo tapa. El antebrazo solo
## se tapa con manga larga; cuello, cabeza y manos quedan al aire.
const BONES := {
	"pelvis": Part.BOTTOM, "thigh": Part.BOTTOM, "calf": Part.BOTTOM,
	"spine": Part.TOP, "clavicle": Part.TOP, "upperarm": Part.TOP, "lowerarm": Part.TOP,
	"foot": Part.SHOES, "ball": Part.SHOES,
}
## Separación de la piel (m): la prenda de arriba cae por fuera del pantalón.
const EASE := {Part.TOP: 0.036, Part.BOTTOM: 0.028, Part.SHOES: 0.02}
const SHOE_COLOR := Color(0.09, 0.08, 0.08)
const LOOKS := {
	&"mecanico": {"top": Color(0.13, 0.22, 0.4), "bottom": Color(0.13, 0.22, 0.4), "long": true},
	&"comerciante": {"top": Color(0.72, 0.2, 0.3), "bottom": Color(0.16, 0.17, 0.25), "long": false},
	&"muelle": {"top": Color(0.85, 0.62, 0.12), "bottom": Color(0.2, 0.24, 0.28), "long": true},
	&"corredor": {"top": Color(0.1, 0.1, 0.12), "bottom": Color(0.2, 0.28, 0.42), "long": true},
}


## Viste el modelo ya montado por el rig y devuelve la prenda, o null sin modelo.
static func dress(model: Node3D, id: StringName) -> MeshInstance3D:
	var body := _body_of(model)
	if body == null:
		return null
	var outfit := MeshInstance3D.new()
	outfit.name = "Outfit"
	outfit.mesh = _cut(body, LOOKS[id])
	outfit.skin = body.skin
	body.add_sibling(outfit)
	outfit.transform = body.transform
	outfit.skeleton = body.skeleton
	return outfit


## El cuerpo es la malla con más vértices, el resto son ojos y cejas.
static func _body_of(model: Node3D) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var most := 0
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var count: int = node.mesh.surface_get_array_len(0) if node.mesh != null else 0
		if count > most:
			most = count
			best = node
	return best


## Prenda que tapa cada enlace del esqueleto con ese atuendo.
static func _parts_of(skin: Skin, long_sleeves: bool) -> PackedInt32Array:
	var parts := PackedInt32Array()
	for bind in skin.get_bind_count():
		var bone := String(skin.get_bind_name(bind))
		var part := Part.SKIN
		for prefix: String in BONES:
			if bone.begins_with(prefix) and (long_sleeves or prefix != "lowerarm"):
				part = BONES[prefix]
		parts.append(part)
	return parts


## Triángulos del cuerpo tapados por alguna prenda, separados de la piel.
static func _cut(body: MeshInstance3D, look: Dictionary) -> ArrayMesh:
	var arrays := body.mesh.surface_get_arrays(0)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var worn := _worn(arrays, _parts_of(body.skin, look["long"]))
	var colors := {Part.TOP: look["top"], Part.BOTTOM: look["bottom"], Part.SHOES: SHOE_COLOR}
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, index.size(), 3):
		var a := worn[index[i]]
		var b := worn[index[i + 1]]
		# Manda la prenda de la mayoría: así dos vecinas no dejan rendija.
		var part := a if a == b or a == worn[index[i + 2]] else b
		if part != Part.SKIN:
			for corner in 3:
				_add_vertex(tool, arrays, index[i + corner], EASE[part], colors[part])
	tool.index()
	tool.set_material(_cloth())
	return tool.commit()


## Prenda de cada vértice, según el hueso que más lo mueve.
static func _worn(arrays: Array, parts: PackedInt32Array) -> PackedInt32Array:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var worn := PackedInt32Array()
	for vertex in arrays[Mesh.ARRAY_VERTEX].size():
		var top: int = vertex * 4
		for k in range(vertex * 4 + 1, vertex * 4 + 4):
			if weights[k] > weights[top]:
				top = k
		worn.append(parts[bones[top]])
	return worn


static func _add_vertex(tool: SurfaceTool, arrays: Array, vertex: int, ease_out: float,
		color: Color) -> void:
	var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][vertex]
	tool.set_normal(normal)
	tool.set_color(color)
	tool.set_bones(arrays[Mesh.ARRAY_BONES].slice(vertex * 4, vertex * 4 + 4))
	tool.set_weights(arrays[Mesh.ARRAY_WEIGHTS].slice(vertex * 4, vertex * 4 + 4))
	tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][vertex] + normal * ease_out)


static func _cloth() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
