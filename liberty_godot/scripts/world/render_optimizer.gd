class_name RenderOptimizer
extends RefCounted
## Optimiza el render de un subárbol estático (distrito, muelle…) sin tocar la física:
## - Funde MeshInstance3D equivalentes en MultiMeshInstance3D por celda XZ.
## - Quita las sombras a props pequeños, planos y medios (hasta `shadow_size`).
## - Pone visibility_range a los props pequeños.
## Solo toca MeshInstance3D "seguros": nada bajo scripts, grupos, cuerpos que se
## mueven o animaciones. CollisionShape3D y StaticBody3D nunca se modifican.
## Presupuesto de 75 FPS: FSR 1.0 al 75 % + SMAA y sombras a 55 m (tabla en
## graphics_presets.gd); aquí se recorta lo que cuesta por objeto y por sombra.

## Meta que marca una raíz ya procesada (idempotencia).
const RenderOptimizerBatch := preload("res://scripts/world/render_optimizer_batch.gd")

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
	"min_instances": 2,                      # instancias mínimas para crear un MultiMesh
	"small_size": 3.0, "flat_height": 0.35,  # prop pequeño (dimensión máx.) / plano
	"shadow_size": 6.0,                      # sin sombra por debajo de esta dimensión
	"range_end": 85.0, "range_margin": 10.0, # visibility_range de props pequeños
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
	o["range_end"] = clampf(float(o["range_end"]), 70.0, 100.0)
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
		var info := RenderOptimizerBatch.describe(entry[0], entry[1], o, canon, COPIED, OFF)
		if info.is_empty():
			loose.append(entry)
		else:
			(groups.get_or_add(info["key"], []) as Array).append([entry[0], entry[1], info])
	for key in groups:
		var members: Array = groups[key]
		if members.size() >= int(o["min_instances"]):
			RenderOptimizerBatch.build_batch(root, members, o, result, COPIED, OFF)
		else:
			loose.append_array(members)
	for entry in loose:
		RenderOptimizerBatch.tune_single(entry[0], entry[1], o, result, OFF)
	for key in EMPTY:
		_totals[key] += int(result[key])
	return result


## Cifras acumuladas desde el último reset_stats().
static func stats() -> Dictionary: return _totals.duplicate()


static func reset_stats() -> void: _totals = EMPTY.duplicate()


## Trocea por celdas XZ (espacio local) un MultiMesh global como los de StaticBatch:
## se poda entero por su AABB y uno que cubre el distrito nunca sale del frustum.
## El original se queda la primera celda (conserva nombre y referencias); el resto
## van como hermanos en su meta "split_parts". Devuelve cuántas cubren las celdas.
static func split_multimesh_by_cell(mmi: MultiMeshInstance3D, cell := 64.0) -> int:
	var mm := mmi.multimesh if mmi != null else null
	if mm == null or mmi.get_parent() == null or mm.transform_format != MultiMesh.TRANSFORM_3D \
			or mm.use_colors or mm.use_custom_data:
		return 0 if mm == null else 1
	var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	var buckets: Dictionary = {}
	for i in count:
		var c := RenderOptimizerBatch.cell_index(mm.get_instance_transform(i).origin, cell)
		(buckets.get_or_add(c, []) as Array).append(i)
	if buckets.size() <= 1:
		return buckets.size()
	var siblings: Array = []
	var first := true
	for c in buckets:
		var ids: Array = buckets[c]
		var part := MultiMesh.new()
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.mesh = mm.mesh
		part.instance_count = ids.size()
		for k in ids.size():
			part.set_instance_transform(k, mm.get_instance_transform(ids[k]))
		if first:
			first = false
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
	for c in children:
		if c is AnimationMixer: return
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
	for group in node.get_groups():
		if not String(group).begins_with("_"):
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
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0: continue
		var value: Variant = root.get(prop["name"])
		var items: Array = value if value is Array else [value]
		if value is Dictionary:
			items = (value as Dictionary).keys() + (value as Dictionary).values()
		for item in items:
			if typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Node:
				out[item] = true
	return out

