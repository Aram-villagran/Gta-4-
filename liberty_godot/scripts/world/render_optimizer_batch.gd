extends RefCounted
## Descriptores, canonicalización de PrimitiveMesh, rangos y lotes MultiMesh de RenderOptimizer.
## Sin class_name: se importa mediante preload().


## Clave de agrupación y datos del lote; vacío si la malla no se puede fundir.
static func describe(mi: MeshInstance3D, xform: Transform3D, o: Dictionary,
		canon: Dictionary, copied: Array, off: int) -> Dictionary:
	if mi.get_child_count() > 0 or not mi.visibility_parent.is_empty() 			or mi.custom_aabb.has_volume():
		return {}
	var material: Material = mi.material_override
	if material == null:
		# Con varias superficies solo vale el mismo override en todas (equivale
		# a material_override); si no, no se agrupa.
		material = mi.get_surface_override_material(0)
		for i in range(1, mi.mesh.get_surface_count()):
			if mi.get_surface_override_material(i) != material:
				return {}
	var box: AABB = xform * mi.mesh.get_aabb()
	var max_dim := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var small := max_dim < float(o["small_size"])
	var flat := box.size.y < float(o["flat_height"])
	var shadow: int = off if (small or flat or max_dim < float(o["shadow_size"])) else mi.cast_shadow
	var ranged: bool = small and wants_range(mi, o)
	var shape := canonical(mi.mesh, canon)
	# Los lotes con rango usan celda menor: el rango mide hasta el centro del AABB.
	var cell := cell_index(xform.origin, float(o["small_cell"] if ranged else o["cell"]))
	var key: Array = [shape[0], material, shadow, ranged, cell]
	for prop in copied:
		key.append(mi.get(prop))
	return {"material": material, "shadow": shadow, "ranged": ranged, "key": key,
		"mesh": shape[0], "scale": shape[1]}


## Las PrimitiveMesh con los mismos parámetros son intercambiables aunque sean
## recursos distintos (cada caja de los builders crea su BoxMesh). Una BoxMesh
## se normaliza además a cubo unitario con la medida en la escala de la
## instancia: sus UV no dependen del tamaño, así que el aspecto no cambia.
static func canonical(mesh: Mesh, canon: Dictionary) -> Array:
	if not mesh is PrimitiveMesh:
		return [mesh, Vector3.ONE]
	var scale := Vector3.ONE
	var box := mesh as BoxMesh
	if box != null and not box.add_uv2 and box.size.x * box.size.y * box.size.z > 0.0:
		scale = box.size
	var signature: Array = [mesh.get_class()]
	for prop in mesh.get_property_list():
		var prop_name := String(prop["name"])
		if int(prop["usage"]) & PROPERTY_USAGE_STORAGE == 0 or prop_name == "script" 				or prop_name.begins_with("resource_") or (prop_name == "size" and scale != Vector3.ONE):
			continue
		signature.append(mesh.get(prop_name))
	if not canon.has(signature):
		canon[signature] = mesh.duplicate() if scale != Vector3.ONE else mesh
		if scale != Vector3.ONE:
			(canon[signature] as BoxMesh).size = Vector3.ONE
	return [canon[signature], scale]


static func cell_index(origin: Vector3, cell: float) -> Vector2i:
	return Vector2i(floori(origin.x / maxf(1.0, cell)), floori(origin.z / maxf(1.0, cell)))


## Transformaciones de las `count` primeras instancias agrupadas por celda XZ.
static func bucket_by_cell(mm: MultiMesh, count: int, cell: float,
		source: Array[Transform3D]) -> Dictionary:
	var buckets: Dictionary = {}
	for i in count:
		var xform := mm.get_instance_transform(i) if source.is_empty() else source[i]
		(buckets.get_or_add(cell_index(xform.origin, cell), []) as Array).append(xform)
	return buckets


static func make_part(mesh: Mesh, transforms: Array) -> MultiMesh:
	var part := MultiMesh.new()
	part.transform_format = MultiMesh.TRANSFORM_3D
	part.mesh = mesh
	part.instance_count = transforms.size()
	for i in transforms.size():
		part.set_instance_transform(i, transforms[i])
	return part


## No se amplía un rango que ya era más corto.
static func wants_range(gi: GeometryInstance3D, o: Dictionary) -> bool:
	return gi.visibility_range_end <= 0.0 or gi.visibility_range_end > float(o["range_end"])


## Corte seco al final del rango. VISIBILITY_RANGE_FADE_SELF manda la geometría
## al pase transparente mientras se funde (sin prepass de profundidad y con
## ordenación por objeto): cuesta más de lo que ahorra en props pequeños.
static func apply_range(gi: GeometryInstance3D, o: Dictionary) -> void:
	gi.visibility_range_end = float(o["range_end"])
	gi.visibility_range_end_margin = float(o["range_margin"])
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func build_batch(root: Node3D, members: Array, o: Dictionary,
		result: Dictionary, copied: Array, off: int) -> void:
	var first: MeshInstance3D = members[0][0]
	var info: Dictionary = members[0][2]
	var built := _make_multimesh(members, info["mesh"], off)
	var multimesh: MultiMesh = built["multimesh"]
	var had_shadow: bool = built["had_shadow"]
	var batch := MultiMeshInstance3D.new()
	var cell: Vector2i = (info["key"] as Array)[4]
	var mesh_name: String = first.mesh.resource_name if first.mesh.resource_name != "" 		else first.mesh.get_class()
	batch.name = "RO_%s_%s_c%d_%d_x%d" % [mesh_name, first.name, cell.x, cell.y, members.size()]
	batch.multimesh = multimesh
	batch.material_override = info["material"]
	batch.cast_shadow = info["shadow"]
	for prop in copied:
		batch.set(prop, first.get(prop))
	if info["ranged"]:
		apply_range(batch, o)
		result["ranged"] += 1
	if had_shadow and batch.cast_shadow == off:
		result["shadows_disabled"] += 1
	root.add_child(batch)
	# Solo se quita el propio MeshInstance3D (sin hijos): cuerpos y formas quedan.
	for member in members:
		var mi: MeshInstance3D = member[0]
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	result["meshes_batched"] += members.size()
	result["meshes_removed"] += members.size()
	result["batches_created"] += 1


static func _make_multimesh(members: Array, mesh: Mesh, off: int) -> Dictionary:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = members.size()
	var had_shadow := false
	for i in members.size():
		var scale: Vector3 = (members[i][2] as Dictionary)["scale"]
		multimesh.set_instance_transform(i, (members[i][1] as Transform3D).scaled_local(scale))
		had_shadow = had_shadow or (members[i][0] as MeshInstance3D).cast_shadow != off
	return {"multimesh": multimesh, "had_shadow": had_shadow}


## MeshInstance3D seguro que se queda suelto: solo sombras y rango.
static func tune_single(mi: MeshInstance3D, xform: Transform3D, o: Dictionary,
		result: Dictionary, off: int) -> void:
	var box: AABB = xform * mi.mesh.get_aabb()
	var max_dim := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var small := max_dim < float(o["small_size"])
	if (small or box.size.y < float(o["flat_height"])
			or max_dim < float(o["shadow_size"])) and mi.cast_shadow != off:
		mi.cast_shadow = off
		result["shadows_disabled"] += 1
	if small and wants_range(mi, o):
		apply_range(mi, o)
		result["ranged"] += 1
