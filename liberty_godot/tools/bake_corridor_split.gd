extends RefCounted
## Parte la malla cercana de una celda en cuartos y le agrega a cada uno su malla de
## sombra: solo posiciones, con los vértices repetidos soldados.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")


static func quarters(forge: Forge, center: Vector2) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if forge.is_empty():
		return out
	var arrays := forge.commit().surface_get_arrays(0)
	for indices in _sort(arrays, center):
		if not indices.is_empty():
			out.append(with_shadow(_mesh(_pick(arrays, indices))))
	return out


static func with_shadow(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var seen: Dictionary[Vector3, int] = {}
	var welded := PackedVector3Array()
	var indices := PackedInt32Array()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		var p := verts[index]
		if not seen.has(p):
			seen[p] = welded.size()
			welded.append(p)
		indices.append(seen[p])
	var slim := []
	slim.resize(Mesh.ARRAY_MAX)
	slim[Mesh.ARRAY_VERTEX] = welded
	slim[Mesh.ARRAY_INDEX] = indices
	mesh.shadow_mesh = ArrayMesh.new()
	mesh.shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, slim)
	return mesh


## Índices de cada cuarto según el centro del triángulo: ninguno se corta ni se repite.
static func _sort(arrays: Array, center: Vector2) -> Array[PackedInt32Array]:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for k in range(0, indices.size(), 3):
		var sum := verts[indices[k]] + verts[indices[k + 1]] + verts[indices[k + 2]]
		var part := int(sum.x > center.x * 3.0) + 2 * int(sum.z > center.y * 3.0)
		out[part].append_array(indices.slice(k, k + 3))
	return out


static func _pick(arrays: Array, indices: PackedInt32Array) -> Array:
	var slot: Dictionary[int, int] = {}
	var custom := PackedByteArray()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in indices.size():
		var from := indices[i]
		if not slot.has(from):
			slot[from] = verts.size()
			verts.append(arrays[Mesh.ARRAY_VERTEX][from])
			normals.append(arrays[Mesh.ARRAY_NORMAL][from])
			colors.append(arrays[Mesh.ARRAY_COLOR][from])
			uvs.append(arrays[Mesh.ARRAY_TEX_UV][from])
			custom.append_array(arrays[Mesh.ARRAY_CUSTOM0].slice(from * 4, from * 4 + 4))
		indices[i] = slot[from]
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_CUSTOM0] = custom
	out[Mesh.ARRAY_INDEX] = indices
	return out


static func _mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Forge.FORMAT)
	return mesh
