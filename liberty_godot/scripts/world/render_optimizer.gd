class_name RenderOptimizer
extends RefCounted
## Optimiza el render de un subárbol estático (distrito, muelle…) sin tocar la física:
## - Funde MeshInstance3D equivalentes en MultiMeshInstance3D por celda XZ.
## - Quita las sombras a props pequeños y a piezas planas.
## - Pone visibility_range a los props pequeños.
## Solo toca MeshInstance3D "seguros": nada bajo scripts, grupos, cuerpos que se
## mueven o animaciones. CollisionShape3D y StaticBody3D nunca se modifican.

## Meta que marca una raíz ya procesada (idempotencia).
const META_DONE := &"render_optimized"
## Grupos de actores que se mueven: una raíz en ellos no se procesa. Bajo la
## raíz, cualquier nodo con grupo ya corta su subárbol entero.
const DYNAMIC_GROUPS: Array[StringName] = [&"player", &"player_vehicle", &"vehicles",
	&"traffic", &"police", &"police_officers", &"police_dogs", &"police_air",
	&"police_armored", &"pedestrians", &"peds_hostile", &"brawlers", &"traffic_lights",
	&"emergency", &"ambulances", &"fire_trucks", &"wrecks", &"explosives", &"hydrants",
	&"breakable_windows", &"spike_strips", &"roadblocks", &"money_pickups", &"camera"]
const DEFAULTS := {
	"cell": 64.0, "small_cell": 32.0,        # celda XZ (m): lotes normales / con rango
	"min_instances": 3,                      # instancias mínimas para crear un MultiMesh
	"small_size": 3.0, "flat_height": 0.35,  # prop pequeño (dimensión máx.) / plano (altura)
	"range_end": 95.0, "range_margin": 10.0, # visibility_range de props pequeños (85–110)
	"skip_groups": [],
}
const EMPTY := {"batches_created": 0, "meshes_batched": 0, "meshes_removed": 0,
	"shadows_disabled": 0, "ranged": 0, "roots": 0}
## Propiedades de GeometryInstance3D que el lote hereda de la primera malla.
const COPIED := ["layers", "gi_mode", "visibility_range_begin", "visibility_range_begin_margin",
	"visibility_range_end", "visibility_range_end_margin", "visibility_range_fade_mode"]
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _totals: Dictionary = EMPTY.duplicate()


## Procesa `root` una sola vez y devuelve las cifras de esta pasada.
static func optimize_world(root: Node3D, opts := {}) -> Dictionary:
	var result: Dictionary = EMPTY.duplicate()
	if root == null or not is_instance_valid(root) or root.has_meta(META_DONE):
		return result
	root.set_meta(META_DONE, true)
	var o: Dictionary = DEFAULTS.duplicate()
	o.merge(opts, true)
	o["range_end"] = clampf(float(o["range_end"]), 85.0, 110.0)
	for group in (o["skip_groups"] as Array) + Array(DYNAMIC_GROUPS):
		if root.is_in_group(StringName(group)):
			return result
	result["roots"] = 1
	var found: Array = []
	_collect(root, Transform3D.IDENTITY, _protected_nodes(root), found)
	var groups: Dictionary = {}
	var loose: Array = []
	var canon: Dictionary = {}
	for entry in found:
		var info := _describe(entry[0], entry[1], o, canon)
		if info.is_empty():
			loose.append(entry)
		else:
			(groups.get_or_add(info["key"], []) as Array).append([entry[0], entry[1], info])
	for key in groups:
		var members: Array = groups[key]
		if members.size() >= int(o["min_instances"]):
			_build_batch(root, members, o, result)
		else:
			loose.append_array(members)
	for entry in loose:
		_tune_single(entry[0], entry[1], o, result)
	for key in EMPTY:
		_totals[key] += int(result[key])
	return result


## Cifras acumuladas desde el último reset_stats().
static func stats() -> Dictionary:
	return _totals.duplicate()


static func reset_stats() -> void:
	_totals = EMPTY.duplicate()


## Trocea por celdas XZ (espacio local del nodo) un MultiMesh global como los de
## StaticBatch: se poda entero por su AABB y uno que cubre el distrito nunca sale
## del frustum. El original se queda la primera celda (conserva nombre y
## referencias); el resto van como hermanos, listados en su meta "split_parts".
## Devuelve cuántos MultiMeshInstance3D cubren ahora esas instancias.
static func split_multimesh_by_cell(mmi: MultiMeshInstance3D, cell := 64.0) -> int:
	var mm := mmi.multimesh if mmi != null else null
	if mm == null or mmi.get_parent() == null or mm.transform_format != MultiMesh.TRANSFORM_3D \
			or mm.use_colors or mm.use_custom_data:
		return 0 if mm == null else 1
	var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	var buckets: Dictionary = {}
	for i in count:
		var c := _cell_index(mm.get_instance_transform(i).origin, cell)
		(buckets.get_or_add(c, []) as Array).append(i)
	if buckets.size() <= 1:
		return buckets.size()
	var siblings: Array = []
	for c in buckets:
		var ids: Array = buckets[c]
		var part := MultiMesh.new()
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.mesh = mm.mesh
		part.instance_count = ids.size()
		for k in ids.size():
			part.set_instance_transform(k, mm.get_instance_transform(ids[k]))
		if c == buckets.keys()[0]:
			mmi.multimesh = part
			continue
		var node := mmi.duplicate(0) as MultiMeshInstance3D
		node.multimesh = part
		node.name = "%s_c%d_%d" % [mmi.name, c.x, c.y]
		mmi.add_sibling(node)
		siblings.append(node)
	mmi.set_meta(&"split_parts", siblings)
	return siblings.size() + 1


## Recorre el subárbol componiendo las transformaciones locales: funciona aunque
## la raíz aún no esté en el árbol. Corta la rama en cuanto algo no es seguro.
static func _collect(node: Node, xform: Transform3D, protected: Dictionary, out: Array) -> void:
	var children := node.get_children()
	# Un AnimationPlayer/AnimationTree puede animar a cualquier hermano o a su
	# descendencia: ese nivel entero queda fuera.
	if children.any(func(c: Node) -> bool: return c is AnimationMixer):
		return
	for child in children:
		if not _is_safe_node(child, protected):
			continue
		var local: Transform3D = xform * (child as Node3D).transform
		if child is MeshInstance3D and _is_static_mesh(child):
			out.append([child, local])
		_collect(child, local, protected, out)


static func _is_safe_node(node: Node, protected: Dictionary) -> bool:
	if not node is Node3D or protected.has(node) or node.get_script() != null \
			or (node as Node3D).top_level or not (node as Node3D).visible:
		return false
	if node.get_groups().any(func(g: StringName) -> bool: return not String(g).begins_with("_")):
		return false
	# Solo StaticBody3D puro: AnimatableBody3D hereda de él pero se mueve.
	if node is CollisionObject3D and (not node is StaticBody3D or node is AnimatableBody3D):
		return false
	return not (node is Skeleton3D or node is BoneAttachment3D or node is VehicleWheel3D
		or node is PathFollow3D or node is SoftBody3D)


static func _is_static_mesh(mi: MeshInstance3D) -> bool:
	return mi.mesh != null and mi.skin == null \
		and not (mi.get_node_or_null(mi.skeleton) is Skeleton3D) \
		and not (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0)


## Nodos a los que apunta una variable del script de la raíz (directa, en Array
## o en Dictionary): el script los usa luego, así que ni ellos ni su subárbol
## se tocan (p. ej. el tren que mueve elevated_train.gd).
static func _protected_nodes(root: Node) -> Dictionary:
	var out: Dictionary = {}
	for prop in root.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var value: Variant = root.get(prop["name"])
		var items: Array = value if value is Array else [value]
		if value is Dictionary:
			items = (value as Dictionary).keys() + (value as Dictionary).values()
		for item in items:
			if typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Node:
				out[item] = true
	return out


## Clave de agrupación y datos del lote; vacío si la malla no se puede fundir.
static func _describe(mi: MeshInstance3D, xform: Transform3D, o: Dictionary,
		canon: Dictionary) -> Dictionary:
	if mi.get_child_count() > 0 or not mi.visibility_parent.is_empty() \
			or mi.custom_aabb.has_volume():
		return {}
	var material: Material = mi.material_override
	var overrides: Array = range(mi.mesh.get_surface_count()).map(
		func(i: int) -> Material: return mi.get_surface_override_material(i))
	if material == null and overrides.any(func(m: Variant) -> bool: return m != null):
		# Con varias superficies solo vale el mismo override en todas (equivale
		# a material_override); si no, no se agrupa.
		if overrides.count(overrides[0]) != overrides.size():
			return {}
		material = overrides[0]
	var size := _sizes(mi, xform, o)
	var shadow: int = OFF if size["small"] or size["flat"] else mi.cast_shadow
	var ranged: bool = size["small"] and _wants_range(mi, o)
	var shape := _canonical(mi.mesh, canon)
	# Los lotes con rango usan celda menor: el rango se mide hasta el centro del
	# AABB del MultiMesh y con 64 m un prop del borde se cortaría ~45 m antes.
	var cell := _cell_index(xform.origin, float(o["small_cell"] if ranged else o["cell"]))
	var key: Array = [shape[0], material, shadow, ranged, cell]
	for prop in COPIED:
		key.append(mi.get(prop))
	return {"material": material, "shadow": shadow, "ranged": ranged, "key": key,
		"mesh": shape[0], "scale": shape[1]}


## Las PrimitiveMesh con los mismos parámetros son intercambiables aunque sean
## recursos distintos (cada caja de los builders crea su BoxMesh). Una BoxMesh
## se normaliza además a cubo unitario con la medida en la escala de la
## instancia: sus UV no dependen del tamaño, así que el aspecto no cambia.
static func _canonical(mesh: Mesh, canon: Dictionary) -> Array:
	if not mesh is PrimitiveMesh:
		return [mesh, Vector3.ONE]
	var scale := Vector3.ONE
	var box := mesh as BoxMesh
	if box != null and not box.add_uv2 and box.size.x * box.size.y * box.size.z > 0.0:
		scale = box.size
	var signature: Array = [mesh.get_class()]
	for prop in mesh.get_property_list():
		var prop_name := String(prop["name"])
		if int(prop["usage"]) & PROPERTY_USAGE_STORAGE == 0 or prop_name == "script" \
				or prop_name.begins_with("resource_") or (prop_name == "size" and scale != Vector3.ONE):
			continue
		signature.append(mesh.get(prop_name))
	if not canon.has(signature):
		canon[signature] = mesh.duplicate() if scale != Vector3.ONE else mesh
		if scale != Vector3.ONE:
			(canon[signature] as BoxMesh).size = Vector3.ONE
	return [canon[signature], scale]


static func _cell_index(origin: Vector3, cell: float) -> Vector2i:
	return Vector2i(floori(origin.x / maxf(1.0, cell)), floori(origin.z / maxf(1.0, cell)))


## AABB ya transformada: "small" (prop pequeño) y "flat" (acera, marca vial,
## bordillo, alcantarilla, señal plana).
static func _sizes(mi: MeshInstance3D, xform: Transform3D, o: Dictionary) -> Dictionary:
	var box: AABB = xform * mi.mesh.get_aabb()
	return {"small": maxf(box.size.x, maxf(box.size.y, box.size.z)) < float(o["small_size"]),
		"flat": box.size.y < float(o["flat_height"])}


## No se amplía un rango que ya era más corto.
static func _wants_range(gi: GeometryInstance3D, o: Dictionary) -> bool:
	return gi.visibility_range_end <= 0.0 or gi.visibility_range_end > float(o["range_end"])


## Corte seco al final del rango. VISIBILITY_RANGE_FADE_SELF manda la geometría
## al pase transparente mientras se funde (sin prepass de profundidad y con
## ordenación por objeto): cuesta más de lo que ahorra en props pequeños.
static func _apply_range(gi: GeometryInstance3D, o: Dictionary) -> void:
	gi.visibility_range_end = float(o["range_end"])
	gi.visibility_range_end_margin = float(o["range_margin"])
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func _build_batch(root: Node3D, members: Array, o: Dictionary, result: Dictionary) -> void:
	var first: MeshInstance3D = members[0][0]
	var info: Dictionary = members[0][2]
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = info["mesh"]
	multimesh.instance_count = members.size()
	var had_shadow := false
	for i in members.size():
		var scale: Vector3 = (members[i][2] as Dictionary)["scale"]
		multimesh.set_instance_transform(i, (members[i][1] as Transform3D).scaled_local(scale))
		had_shadow = had_shadow or (members[i][0] as MeshInstance3D).cast_shadow != OFF
	var batch := MultiMeshInstance3D.new()
	var cell: Vector2i = (info["key"] as Array)[4]
	var mesh_name := first.mesh.resource_name if first.mesh.resource_name != "" else first.mesh.get_class()
	batch.name = "RO_%s_%s_c%d_%d_x%d" % [mesh_name, first.name, cell.x, cell.y, members.size()]
	batch.multimesh = multimesh
	batch.material_override = info["material"]
	batch.cast_shadow = info["shadow"]
	for prop in COPIED:
		batch.set(prop, first.get(prop))
	if info["ranged"]:
		_apply_range(batch, o)
		result["ranged"] += 1
	if had_shadow and batch.cast_shadow == OFF:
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


## MeshInstance3D seguro que se queda suelto: solo sombras y rango.
static func _tune_single(mi: MeshInstance3D, xform: Transform3D, o: Dictionary,
		result: Dictionary) -> void:
	var size := _sizes(mi, xform, o)
	if (size["small"] or size["flat"]) and mi.cast_shadow != OFF:
		mi.cast_shadow = OFF
		result["shadows_disabled"] += 1
	if size["small"] and _wants_range(mi, o):
		_apply_range(mi, o)
		result["ranged"] += 1
