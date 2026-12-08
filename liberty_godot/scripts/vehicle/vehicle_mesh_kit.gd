extends RefCounted
## Primitivas y fusión de las piezas visuales de un vehículo de tráfico.
## Las piezas se montan como MeshInstance3D normales y después se funden en una
## sola malla con una superficie por material: la transformación de cada pieza
## queda horneada en espacio del nodo destino, así que geometría, materiales y
## sombras son idénticos y solo baja el número de objetos dibujados.

const MESH_CLASS := "MeshInstance3D"


static func box(parent: Node3D, node_name: String, position3: Vector3,
		size: Vector3, material: Material, tilt := 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	instance.rotation.x = tilt
	parent.add_child(instance)
	return instance


static func cylinder(parent: Node3D, node_name: String, position3: Vector3,
		radius: float, height: float, material: Material,
		tilt := 0.0, segments := 18) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	instance.rotation.x = tilt
	parent.add_child(instance)
	return instance


## Funde bajo parent todas las mallas salvo las conservadas por nombre y las que
## cuelgan de una rueda física (el motor les da suspensión y dirección).
static func merge_all(parent: Node3D, kept_names: Array,
		node_name: String) -> MeshInstance3D:
	var parts := _collect(parent, kept_names)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = _build_mesh(parts, parent)
	parent.add_child(instance)
	_discard(parts)
	return instance


## Funde los MeshInstance3D hijos de target dentro de su propia malla.
static func merge_into(target: MeshInstance3D) -> void:
	var parts := _collect(target, [])
	target.mesh = _build_mesh(parts, target)
	_discard(parts)


static func _collect(root: Node3D, kept_names: Array) -> Array:
	var parts: Array = []
	for node in root.find_children("*", MESH_CLASS, true, false):
		if kept_names.has(String(node.name)) or _on_wheel(node, root):
			continue
		parts.append(node)
	return parts


static func _on_wheel(node: Node, root: Node3D) -> bool:
	var current: Node = node
	while current != null and current != root:
		if current is VehicleWheel3D:
			return true
		current = current.get_parent()
	return false


## Una superficie por material, en el orden en que aparecen las piezas.
static func _build_mesh(parts: Array, space: Node3D) -> ArrayMesh:
	var buckets := {}
	for node in parts:
		var part := node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		var xform := _relative_transform(part, space)
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface)
			var key := material.get_instance_id() if material != null else 0
			var bucket: Dictionary = buckets.get(key,
				{"material": material, "entries": []})
			(bucket["entries"] as Array).append([part.mesh, surface, xform])
			buckets[key] = bucket
	var merged := ArrayMesh.new()
	for key in buckets:
		var bucket: Dictionary = buckets[key]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry in bucket["entries"]:
			tool.append_from(entry[0] as Mesh, int(entry[1]), entry[2] as Transform3D)
		var surface := merged.get_surface_count()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
			tool.commit_to_arrays())
		merged.surface_set_material(surface, bucket["material"] as Material)
	return merged


## Transformación de node respecto del espacio de space (sin usar el árbol).
static func _relative_transform(node: Node3D, space: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != space:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


## Desengancha y libera las piezas ya fundidas, de la más externa a la más
## interna, para que ninguna se libere dos veces.
static func _discard(parts: Array) -> void:
	for node in parts:
		var part := node as Node
		if part != null and part.get_parent() != null:
			part.get_parent().remove_child(part)
	for node in parts:
		var part := node as Node
		if part != null:
			part.free()
