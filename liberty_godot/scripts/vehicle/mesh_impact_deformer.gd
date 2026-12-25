class_name MeshImpactDeformer
extends RefCounted

const MAX_SINGLE_DENT_M := 0.16
const MAX_TOTAL_DENT_M := 0.28
const MIN_RADIUS_M := 0.25
const MAX_RADIUS_M := 1.15
const CABIN_PROTECT_Y_MIN := 0.58
const CABIN_PROTECT_Z_SPAN := 0.65
const CABIN_PROTECT_X_SPAN := 0.62

static func _sanitize_vec3(v: Vector3) -> Vector3:
	var x := VehicleZoneDamage.sanitize_float(v.x, 0.0)
	var y := VehicleZoneDamage.sanitize_float(v.y, 0.0)
	var z := VehicleZoneDamage.sanitize_float(v.z, 0.0)
	return Vector3(x, y, z)

static func is_protected_cabin_vertex(v: Vector3) -> bool:
	if v.y < CABIN_PROTECT_Y_MIN:
		return false
	return absf(v.x) <= CABIN_PROTECT_X_SPAN and absf(v.z) <= CABIN_PROTECT_Z_SPAN

## Dirección unitaria del hundimiento. Sin una válida, apunta del golpe hacia el centro.
static func _inward(inward_dir: Vector3, hit: Vector3) -> Vector3:
	var dir := _sanitize_vec3(inward_dir)
	if dir.length_squared() >= 0.0001:
		return dir.normalized()
	return -hit.normalized() if hit.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)

static func deform_vertices_gaussian(
	vertices: PackedVector3Array,
	rest_vertices: PackedVector3Array,
	impact_local: Vector3,
	inward_dir: Vector3,
	amplitude_m: float,
	radius_m: float
) -> int:
	var count := mini(vertices.size(), rest_vertices.size())
	if count == 0:
		return 0
	var amp := clampf(VehicleZoneDamage.sanitize_float(amplitude_m, 0.0), 0.0, MAX_SINGLE_DENT_M)
	if amp <= 0.0005:
		return 0
	var rad := clampf(VehicleZoneDamage.sanitize_float(radius_m, 0.6), MIN_RADIUS_M, MAX_RADIUS_M)
	var hit := _sanitize_vec3(impact_local)
	var dir := _inward(inward_dir, hit)
	var inv_two_sigma2 := 1.0 / (2.0 * rad * rad * 0.25)
	var moved := 0
	for i in range(count):
		var cur := vertices[i]
		if is_protected_cabin_vertex(cur):
			continue
		var d2 := cur.distance_squared_to(hit)
		if d2 > rad * rad * 2.25:
			continue
		var weight := exp(-d2 * inv_two_sigma2)
		var next_pos := cur + dir * (amp * weight)
		var total_offset := next_pos - rest_vertices[i]
		if total_offset.length() > MAX_TOTAL_DENT_M:
			next_pos = rest_vertices[i] + total_offset.normalized() * MAX_TOTAL_DENT_M
		if next_pos.distance_squared_to(cur) > 0.000001:
			vertices[i] = next_pos
			moved += 1
	return moved

static func recompute_smooth_normals(
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	normals: PackedVector3Array
) -> void:
	var v_count := vertices.size()
	if v_count == 0 or normals.size() != v_count:
		return
	normals.fill(Vector3.ZERO)
	var tri_limit := (indices.size() / 3) * 3
	var t := 0
	while t < tri_limit:
		var i0 := indices[t]
		var i1 := indices[t + 1]
		var i2 := indices[t + 2]
		if i0 >= 0 and i0 < v_count and i1 >= 0 and i1 < v_count and i2 >= 0 and i2 < v_count:
			var e1 := vertices[i1] - vertices[i0]
			var e2 := vertices[i2] - vertices[i0]
			var face_n := e2.cross(e1)
			normals[i0] += face_n
			normals[i1] += face_n
			normals[i2] += face_n
		t += 3
	for i in range(v_count):
		var n := normals[i]
		normals[i] = n.normalized() if n.length_squared() > 0.000001 else Vector3.UP

static func restore_rest_shape(
	vertices: PackedVector3Array,
	rest_vertices: PackedVector3Array
) -> void:
	var count := mini(vertices.size(), rest_vertices.size())
	for i in range(count):
		vertices[i] = rest_vertices[i]
