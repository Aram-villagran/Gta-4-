extends RefCounted
## Caras de una retícula de vértices compartidos escrita fila por fila, de -z a +z.
## `MeshForge` solo ofrece caras sueltas, que costarían cuatro vértices cada una.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")


## Une cuatro vértices ya escritos (SO, SE, NE, NO) por la diagonal más corta en altura:
## evita dientes de sierra en crestas y orillas.
static func face(forge: Forge, a: int, b: int, c: int, d: int) -> void:
	var v := forge._verts
	if absf(v[a].y - v[c].y) <= absf(v[b].y - v[d].y):
		forge._indices.append_array([a, c, b, a, d, c])
	else:
		forge._indices.append_array([b, d, c, b, a, d])


static func fill(forge: Forge, base: int, columns: int, rows: int) -> void:
	for j: int in rows - 1:
		for i: int in columns - 1:
			var k := base + j * columns + i
			face(forge, k + columns, k + columns + 1, k + 1, k)
