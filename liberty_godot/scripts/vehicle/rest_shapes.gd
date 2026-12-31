extends RefCounted
## Forma en reposo de la chapa, por malla compartida o por tamaño si es una caja. Se
## guarda durante la carga: pedírsela a la GPU en el primer choque cuesta milisegundos.

## Tramo máximo de chapa sin vértices al subdividir una caja.
const BOX_STEP_M := 0.3

static var _cache: Dictionary = {}


## Guarda los arreglos de una malla compartida mientras se construye, aún en la CPU.
static func remember(mesh: ArrayMesh, surfaces: Array[Array]) -> void:
	_cache[mesh] = surfaces


static func of(mesh: Mesh) -> Array[Array]:
	var key: Variant = (mesh as BoxMesh).size if mesh is BoxMesh else mesh
	if _cache.has(key):
		return _cache[key]
	var read: Array[Array] = []
	if mesh is PrimitiveMesh:  # get_mesh_arrays la calcula en la CPU, sin subirla ni leerla
		var source := subdivided(mesh as BoxMesh) if mesh is BoxMesh else mesh as PrimitiveMesh
		read.append(source.get_mesh_arrays())
	else:
		for i in mesh.get_surface_count():
			read.append(mesh.surface_get_arrays(i))
	if mesh is ArrayMesh or mesh is BoxMesh:  # otra primitiva puede ser de un solo coche
		_cache[key] = read
	return read


## Una caja solo tiene vértices en las esquinas: sin subdividir no puede abollarse.
static func subdivided(box: BoxMesh) -> BoxMesh:
	var fine := BoxMesh.new()
	fine.size = box.size
	fine.subdivide_width = int(box.size.x / BOX_STEP_M)
	fine.subdivide_height = int(box.size.y / BOX_STEP_M)
	fine.subdivide_depth = int(box.size.z / BOX_STEP_M)
	return fine
