extends Resource
## Malla cercana de una celda en cuatro cuartos de 125 m: cámara, oclusión y sombras
## descartan por separado lo que no se ve. Cada cuarto trae su malla de sombra soldada.
## En disco va en un solo bloque ZSTD precedido por su tamaño abierto,
## menor que el .res comprimido por páginas.
## Se abre al asignarse, es decir, en el hilo de carga.

var parts: Array[ArrayMesh] = []
var _bytes := PackedByteArray()

@export_storage var packed: PackedByteArray:
	get:
		return _bytes
	set(bytes):
		parts.clear()
		for pair: Array in bytes_to_var(bytes.slice(4).decompress(bytes.decode_u32(0), FileAccess.COMPRESSION_ZSTD)):
			var mesh := _open(pair[0])
			if not pair[1].is_empty():
				mesh.shadow_mesh = _open(pair[1])
			parts.append(mesh)


## Para el horneado: deja los cuartos comprimidos, listos para guardar.
func store(meshes: Array[ArrayMesh]) -> void:
	var pairs := []
	for mesh in meshes:
		var shadow: Array = mesh.shadow_mesh.get(&"_surfaces") if mesh.shadow_mesh else []
		pairs.append([mesh.get(&"_surfaces"), shadow])
	var raw := var_to_bytes(pairs)
	_bytes.resize(4)
	_bytes.encode_u32(0, raw.size())
	_bytes.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))


static func _open(surfaces: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.set(&"_surfaces", surfaces)
	return mesh
