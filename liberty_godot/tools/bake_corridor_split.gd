extends RefCounted
## Parte la malla cercana de una celda en cuartos y le agrega a cada uno su malla de
## sombra: solo posiciones, con los vértices repetidos soldados. Antes quita lo que nadie
## ve: vértices idénticos, triángulos sin área y repisas chicas por encima de la calle.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
## Desde aquí arriba, el lomo de un alféizar o moldura solo se vería desde el aire.
const LEDGE_Y := 9.0
const LEDGE_AREA := 0.3


static func quarters(forge: Forge, center: Vector2) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if forge.is_empty():
		return out
	var arrays := forge.commit().surface_get_arrays(0)
	arrays[Mesh.ARRAY_INDEX] = _slim(arrays)
	for indices in _sort(arrays, center):
		if not indices.is_empty():
			out.append(with_shadow(_mesh(_pick(arrays, indices))))
	return out


static func vertex_count(parts: Array[ArrayMesh]) -> int:
	var total := 0
	for part in parts:
		total += part.surface_get_array_len(0)
	return total


## Índices sin triángulos invisibles y con los vértices iguales apuntando al primero.
static func _slim(arrays: Array) -> PackedInt32Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var first: Dictionary[Array, int] = {}
	var same := PackedInt32Array()
	same.resize(verts.size())
	for i in verts.size():
		var key := [verts[i], arrays[Mesh.ARRAY_NORMAL][i], arrays[Mesh.ARRAY_COLOR][i],
			arrays[Mesh.ARRAY_TEX_UV][i], arrays[Mesh.ARRAY_CUSTOM0].slice(i * 4, i * 4 + 4)]
		same[i] = first.get_or_add(key, i)
	var out := PackedInt32Array()
	for k in range(0, source.size(), 3):
		if _seen(verts, arrays[Mesh.ARRAY_NORMAL][source[k]], source, k):
			for j in 3:
				out.append(same[source[k + j]])
	return out


static func _seen(verts: PackedVector3Array, normal: Vector3, source: PackedInt32Array, k: int) -> bool:
	var a := verts[source[k]]
	var b := verts[source[k + 1]]
	var c := verts[source[k + 2]]
	var area := (b - a).cross(c - a).length() * 0.5
	if area < 0.00001:
		return false
	return area > LEDGE_AREA or normal.y < 0.95 or minf(a.y, minf(b.y, c.y)) < LEDGE_Y


static func with_shadow(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var seen: Dictionary[Vector3, int] = {}
	var welded := PackedVector3Array()
	var indices := PackedInt32Array()
	var source: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for k in range(0, source.size(), 3):
		if not _casts(verts[source[k]], verts[source[k + 1]], verts[source[k + 2]]):
			continue
		for index in source.slice(k, k + 3):
			var p := verts[index]
			if not seen.has(p):
				seen[p] = welded.size()
				welded.append(p)
			indices.append(seen[p])
	if indices.is_empty():
		return mesh
	var slim := []
	slim.resize(Mesh.ARRAY_MAX)
	slim[Mesh.ARRAY_VERTEX] = welded
	slim[Mesh.ARRAY_INDEX] = indices
	mesh.shadow_mesh = ArrayMesh.new()
	mesh.shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, slim)
	return mesh


## El piso a ras no le da sombra a nada, salvo en la orilla del canal hundido.
static func _casts(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var normal := (b - a).cross(c - a)
	if maxf(a.y, maxf(b.y, c.y)) > 0.3 or absf(normal.y) < normal.length() * 0.99:
		return true
	return a.z > Map.CHANNEL.position.y - 40.0 and a.z < Map.CHANNEL.end.y + 40.0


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
