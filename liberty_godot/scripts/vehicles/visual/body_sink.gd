extends RefCounted
## Acumula geometría de carrocería en una sola superficie. El canal alfa del
## color de vértice dice al shader qué pieza es (chapa, luna, faro...), así un
## coche entero se dibuja con un material y una llamada. Una malla sin color se
## lee como blanco opaco, es decir, chapa: nada del resto del juego cambia.

const PAINT := Color(1.0, 1.0, 1.0, 1.0)
const GLASS := Color(0.02, 0.03, 0.04, 0.7)
const TRIM := Color(0.10, 0.10, 0.11, 0.9)
const DARK := Color(0.03, 0.03, 0.03, 0.9)
const GRILLE := Color(0.16, 0.16, 0.17, 0.85)
const METAL := Color(0.78, 0.80, 0.82, 0.8)
const HEAD := Color(1.0, 0.97, 0.90, 0.6)
const TAIL := Color(0.75, 0.04, 0.03, 0.5)
const REVERSE := Color(0.88, 0.88, 0.85, 0.4)
const LEFT := Color(1.0, 0.45, 0.05, 0.3)
const RIGHT := Color(1.0, 0.45, 0.05, 0.2)
const BEACON_RED := Color(1.0, 0.05, 0.04, 0.1)
const BEACON_BLUE := Color(0.05, 0.15, 1.0, 0.1)
const PLATE := Color(0.88, 0.88, 0.84, 0.9)
## Esquinas de una caja en orden de signo, para biselarla.
const AXES: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]

## Arreglos de la última malla entregada, aún en la CPU: quien abolla los guarda.
var committed: Array = []
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _colors := PackedColorArray()


## Pintura brillante de color fijo (franjas, cajas blancas).
static func gloss(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 0.95)


## Acabado mate de color fijo.
static func matte(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 0.9)


func triangle(points: PackedVector3Array, normals: PackedVector3Array, color: Color) -> void:
	var face := (points[1] - points[0]).cross(points[2] - points[0])
	if face.length_squared() < 1.0e-9:
		return
	# Godot dibuja la cara horaria: el producto vectorial debe mirar adentro.
	var flip := face.dot(normals[0] + normals[1] + normals[2]) > 0.0
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		_verts.append(points[i])
		_norms.append(normals[i])
		_colors.append(color)


## Cuadrilátero a-b-c-d en orden de contorno, las normales dan la orientación.
func quad(p: PackedVector3Array, n: PackedVector3Array, color: Color) -> void:
	triangle(PackedVector3Array([p[0], p[1], p[2]]), PackedVector3Array([n[0], n[1], n[2]]), color)
	triangle(PackedVector3Array([p[0], p[2], p[3]]), PackedVector3Array([n[0], n[2], n[3]]), color)


## Cuadrilátero plano que mira hacia `outward`.
func flat(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, color: Color) -> void:
	var normal := (c - a).cross(d - b)
	if normal.length_squared() < 1.0e-10:
		return
	normal = normal.normalized() * (1.0 if normal.dot(outward) >= 0.0 else -1.0)
	quad(PackedVector3Array([a, b, c, d]),
		PackedVector3Array([normal, normal, normal, normal]), color)


## Caja con aristas achaflanadas: ninguna pieza termina en filo de cubo.
func box(center: Vector3, size: Vector3, color: Color, bevel := 0.02, tilt := 0.0) -> void:
	var half := size * 0.5
	var cut := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.9)
	var turn := Basis(Vector3.RIGHT, tilt)
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			_box_face(center, half, cut, turn, axis, side, color)
	if cut < 0.004:
		return
	for axis in 3:
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				_box_edge(center, half, cut, turn, Vector3i(axis, int(su), int(sv)), color)


func _box_face(center: Vector3, half: Vector3, cut: float, turn: Basis, axis: int,
		side: float, color: Color) -> void:
	var u := AXES[(axis + 1) % 3]
	var v := AXES[(axis + 2) % 3]
	var out := AXES[axis] * side
	var du := u * (half.dot(u) - cut)
	var dv := v * (half.dot(v) - cut)
	var mid := out * half[axis]
	flat(center + turn * (mid - du - dv), center + turn * (mid + du - dv),
		center + turn * (mid + du + dv), center + turn * (mid - du + dv), turn * out, color)


func _box_edge(center: Vector3, half: Vector3, cut: float, turn: Basis, key: Vector3i,
		color: Color) -> void:
	var along := AXES[key.x]
	var u := AXES[(key.x + 1) % 3] * float(key.y)
	var v := AXES[(key.x + 2) % 3] * float(key.z)
	var hu := half.dot(u.abs())
	var hv := half.dot(v.abs())
	var reach := along * (half[key.x] - cut)
	var p1 := u * hu + v * (hv - cut)
	var p2 := u * (hu - cut) + v * hv
	flat(center + turn * (p1 - reach), center + turn * (p1 + reach),
		center + turn * (p2 + reach), center + turn * (p2 - reach), turn * (u + v), color)


## Tubo cerrado a lo largo de `axis` (vector con su longitud).
func tube(from: Vector3, axis: Vector3, radius: float, color: Color, sides := 10,
		end_radius := -1.0) -> void:
	var tip := radius if end_radius < 0.0 else end_radius
	var dir := axis.normalized()
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	for i in sides:
		var a := TAU * float(i) / float(sides)
		var b := TAU * float(i + 1) / float(sides)
		var na := u * cos(a) + v * sin(a)
		var nb := u * cos(b) + v * sin(b)
		quad(PackedVector3Array([from + na * radius, from + nb * radius,
			from + axis + nb * tip, from + axis + na * tip]),
			PackedVector3Array([na, nb, nb, na]), color)
		triangle(PackedVector3Array([from, from + na * radius, from + nb * radius]),
			PackedVector3Array([-dir, -dir, -dir]), color)
		triangle(PackedVector3Array([from + axis, from + axis + na * tip, from + axis + nb * tip]),
			PackedVector3Array([dir, dir, dir]), color)


## Módulo de carga: sección redondeada en X-Y extruida a lo largo de Z.
func module(center: Vector3, size: Vector3, radius: float, color: Color, corner := 3) -> void:
	var ring := _rounded_section(size.x * 0.5, size.y * 0.5, radius, corner)
	var inner := _rounded_section(size.x * 0.5 - 0.03, size.y * 0.5 - 0.03, radius, corner)
	var depth := size.z * 0.5
	for i in ring.size():
		var j := (i + 1) % ring.size()
		var na := _section_normal(ring[i], size, radius)
		var nb := _section_normal(ring[j], size, radius)
		var a := center + Vector3(ring[i].x, ring[i].y, 0.0)
		var b := center + Vector3(ring[j].x, ring[j].y, 0.0)
		var z := Vector3(0.0, 0.0, depth - 0.03)
		quad(PackedVector3Array([a - z, b - z, b + z, a + z]),
			PackedVector3Array([na, nb, nb, na]), color)
		for side: float in [-1.0, 1.0]:
			var c := center + Vector3(inner[i].x, inner[i].y, depth * side)
			var d := center + Vector3(inner[j].x, inner[j].y, depth * side)
			var out := Vector3(0.0, 0.0, side)
			flat(a + z * side, b + z * side, d, c, na + out, color)
			triangle(PackedVector3Array([center + out * depth, c, d]),
				PackedVector3Array([out, out, out]), color)


static func _rounded_section(hx: float, hy: float, radius: float, corner: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for quarter in 4:
		var base := float(quarter) * PI * 0.5
		var mid := Vector2(signf(cos(base + 0.7)) * (hx - radius), signf(sin(base + 0.7)) * (hy - radius))
		for i in corner + 1:
			points.append(mid + Vector2.from_angle(base + PI * 0.5 * float(i) / float(corner)) * radius)
	return points


static func _section_normal(p: Vector2, size: Vector3, radius: float) -> Vector3:
	var core := Vector2(size.x * 0.5 - radius, size.y * 0.5 - radius)
	var away := p - p.clamp(-core, core)
	return Vector3(away.x, away.y, 0.0).normalized()


## Suma otra pieza ya construida, movida por `at`.
func absorb(other: RefCounted, at := Transform3D.IDENTITY) -> void:
	_verts.append_array(at * (other.get(&"_verts") as PackedVector3Array))
	_norms.append_array(Transform3D(at.basis, Vector3.ZERO) * (other.get(&"_norms") as PackedVector3Array))
	_colors.append_array(other.get(&"_colors") as PackedColorArray)


## Una superficie indexada con malla lejana automática: a distancia el mismo
## nodo dibuja muchos menos triángulos sin otra llamada.
func commit(material: Material = null, lods := true) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _planar_uvs()
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	committed = tool.commit_to_arrays()
	if not lods:
		var plain := ArrayMesh.new()
		plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, committed)
		plain.surface_set_material(0, material)
		return plain
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, committed, [], {}, material)
	importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()


func _planar_uvs() -> PackedVector2Array:
	var uvs := PackedVector2Array()
	uvs.resize(_verts.size())
	for i in _verts.size():
		uvs[i] = Vector2(_verts[i].z, _verts[i].y)
	return uvs
