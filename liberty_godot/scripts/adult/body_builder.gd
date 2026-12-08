class_name BodyBuilder
extends RefCounted

const SEGMENTS := 24
const RINGS := 26
const CAP_RINGS := 4
const CAP_PHI := 0.20
const CAP_K := 5.606
const CAP_RISE := 0.12
const WEIGHT_POW := 1.0
const BAND_HI := 0.55

var _st: SurfaceTool
var _origin: Vector3
var _height: float
var _count := 0

func build_volume(kind: int, radius: float, height: float, mass: float, bulge: float, at: Vector3) -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.set_smooth_group(0)
	_origin = at
	_height = height
	_count = 0
	var rings: Array = []
	for i in RINGS:
		var s := float(i) / float(RINGS)
		var t := 1.0 - pow(1.0 - s, 2.0)
		rings.append(_ring(_profile(kind, t, radius, mass, bulge), height * t))
	var rho := radius * CAP_K
	var rim := rho * (1.0 - cos(CAP_PHI * (1.0 - 1.0 / float(CAP_RINGS))))
	var apex_rise := minf(rim, radius * CAP_RISE)
	_st.set_smooth_group(1)
	var seam := _cap_ring(radius, 0.0)
	var outer: PackedInt32Array = seam
	var ck := 2
	while ck < CAP_RINGS:
		var phi := CAP_PHI * (1.0 - float(ck) / float(CAP_RINGS))
		var cap_ring := _cap_ring(rho * sin(phi), apex_rise - rho * (1.0 - cos(phi)))
		_stitch(cap_ring, outer)
		outer = cap_ring
		ck += 1
	var apex := _vert(at + Vector3(0.0, apex_rise, 0.0), 0.0)
	var j := 0
	while j < SEGMENTS:
		_st.add_index(apex)
		_st.add_index(outer[j + 1])
		_st.add_index(outer[j])
		j += 1
	var k := 0
	while k < RINGS - 1:
		_stitch(rings[k], rings[k + 1])
		k += 1
	_st.set_smooth_group(0)
	var pole := _vert(at + Vector3(0.0, -height, 0.0), 1.0)
	var last: PackedInt32Array = rings[RINGS - 1]
	var q := 0
	while q < SEGMENTS:
		_st.add_index(pole)
		_st.add_index(last[q])
		_st.add_index(last[q + 1])
		q += 1
	_st.generate_normals()
	return _st.commit()

func _profile(kind: int, t: float, r_max: float, mass: float, bulge: float) -> float:
	var m := 0.50
	var p := 0.50
	if kind == 1:
		m = 0.44
		p = 0.62
	var base := pow(maxf(1.0 - pow(t, mass), 0.0), m)
	var swell := 1.0 + bulge * pow(sin(PI * pow(t, p)), 2.0)
	return r_max * base * swell

func _stitch(a: PackedInt32Array, b: PackedInt32Array) -> void:
	var j := 0
	while j < SEGMENTS:
		_st.add_index(a[j])
		_st.add_index(a[j + 1])
		_st.add_index(b[j])
		_st.add_index(a[j + 1])
		_st.add_index(b[j + 1])
		_st.add_index(b[j])
		j += 1

func _ring(r: float, drop: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var t := clampf(drop / maxf(_height, 0.001), 0.0, 1.0)
	var w := pow(smoothstep(0.0, BAND_HI, t), WEIGHT_POW)
	var i := 0
	while i <= SEGMENTS:
		var a := TAU * float(i) / float(SEGMENTS)
		var pos := _origin + Vector3(cos(a) * r, -drop, sin(a) * r)
		out.append(_vert(pos, w))
		i += 1
	return out

func _cap_ring(r: float, rise: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var i := 0
	while i <= SEGMENTS:
		var a := TAU * float(i) / float(SEGMENTS)
		var pos := _origin + Vector3(cos(a) * r, rise, sin(a) * r)
		out.append(_vert(pos, 0.0))
		i += 1
	return out

func _vert(pos: Vector3, w: float) -> int:
	_st.set_bones(PackedInt32Array([0, 1, 0, 0]))
	_st.set_weights(PackedFloat32Array([1.0 - w, w, 0.0, 0.0]))
	_st.add_vertex(pos)
	_count += 1
	return _count - 1
