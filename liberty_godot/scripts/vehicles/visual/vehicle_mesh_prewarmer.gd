class_name VehicleMeshPrewarmer
extends RefCounted

var _template_meshes: Dictionary = {}
var _base_vertices: Dictionary = {}
var _base_normals: Dictionary = {}

func prewarm_archetype(arch_id: int) -> ArrayMesh:
	var key := clampi(arch_id, 0, BezierBodyProfile.ARCHETYPE_COUNT - 1)
	if _template_meshes.has(key):
		return _template_meshes[key]
	var profile := BezierBodyProfile.new()
	profile.configure(key)
	var mesh := BezierChassisBuilder.build_chassis_mesh(profile)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_template_meshes[key] = mesh
	_base_vertices[key] = verts.duplicate()
	_base_normals[key] = norms.duplicate()
	return mesh

func prewarm_all_archetypes() -> int:
	for arch_id in range(BezierBodyProfile.ARCHETYPE_COUNT):
		prewarm_archetype(arch_id)
	return _template_meshes.size()

func instantiate_deformable_copy(arch_id: int, scale_mult: Vector3 = Vector3.ONE) -> ArrayMesh:
	var key := clampi(arch_id, 0, BezierBodyProfile.ARCHETYPE_COUNT - 1)
	var tmpl := prewarm_archetype(key)
	var sx := maxf(0.5, BezierBodyProfile.sanitize_float(scale_mult.x, 1.0))
	var sy := maxf(0.5, BezierBodyProfile.sanitize_float(scale_mult.y, 1.0))
	var sz := maxf(0.5, BezierBodyProfile.sanitize_float(scale_mult.z, 1.0))
	var src_arrays := tmpl.surface_get_arrays(0)
	var verts: PackedVector3Array = (_base_vertices[key] as PackedVector3Array).duplicate()
	var norms: PackedVector3Array = (_base_normals[key] as PackedVector3Array).duplicate()
	if not is_equal_approx(sx, 1.0) or not is_equal_approx(sy, 1.0) or not is_equal_approx(sz, 1.0):
		for i in range(verts.size()):
			var v := verts[i]
			var n := norms[i]
			verts[i] = Vector3(v.x * sx, v.y * sy, v.z * sz)
			# La normal escala con la inversa, si no deja de ser perpendicular.
			norms[i] = Vector3(n.x / sx, n.y / sy, n.z / sz).normalized()
	var copy_arrays := []
	copy_arrays.resize(Mesh.ARRAY_MAX)
	copy_arrays[Mesh.ARRAY_VERTEX] = verts
	copy_arrays[Mesh.ARRAY_NORMAL] = norms
	copy_arrays[Mesh.ARRAY_TEX_UV] = src_arrays[Mesh.ARRAY_TEX_UV]
	copy_arrays[Mesh.ARRAY_COLOR] = src_arrays[Mesh.ARRAY_COLOR]
	copy_arrays[Mesh.ARRAY_INDEX] = src_arrays[Mesh.ARRAY_INDEX]
	var inst_mesh := ArrayMesh.new()
	inst_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy_arrays)
	return inst_mesh

func get_cached_count() -> int:
	return _template_meshes.size()

func clear_cache() -> void:
	_template_meshes.clear()
	_base_vertices.clear()
	_base_normals.clear()
