class_name MeshForge
extends RefCounted
## Fragua de geometría: acumula piezas arquitectónicas en búferes planos y entrega un
## ArrayMesh de UNA superficie con el material común del corredor (un draw call).
## Convención: metros, +Y arriba, caras vistas desde fuera en sentido antihorario.
## Por vértice: COLOR.rgb = tinte, COLOR.a = oclusión horneada, UV en metros y
## CUSTOM0 = (capa, modo, parámetro A, parámetro B). Ver corridor_world.gdshader.

enum Layer {
	ASPHALT, SIDEWALK, CONCRETE, SAND, DIRT, ROCK, ASHLAR, STUCCO,
	BRICK_RED, BRICK_TAN, SHUTTER, CORRUGATED, ROOF_TILE, CLIFF, SMOOTH,
}
enum Mode { PBR, ROAD, PAINT, GLASS, LAMP, NEON, METAL, FACADE, TERRAIN }

const FORMAT := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
const FLAT_Y := 0.7

## Transformación que se aplica a todo lo que se añade (posición y giro de la pieza).
var xf := Transform3D.IDENTITY
var tint := Color.WHITE
## Oclusión de los vértices inferiores y superiores de las caras verticales.
var ao_low := 1.0
var ao_high := 1.0

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _custom := PackedByteArray()
var _indices := PackedInt32Array()
var _layer := 0
var _mode := 0
var _a := 0
var _b := 0


## Selecciona el material de las siguientes piezas. `a` y `b` van de 0 a 255.
func paint(layer: Layer, color := Color.WHITE, mode := Mode.PBR, a := 0, b := 0) -> MeshForge:
	_layer = layer
	tint = color
	_mode = mode
	_a = a
	_b = b
	return self


func ambient(low: float, high := 1.0) -> MeshForge:
	ao_low = low
	ao_high = high
	return self


func at(position: Vector3, yaw := 0.0) -> MeshForge:
	xf = Transform3D(Basis(Vector3.UP, yaw), position)
	return self


## Cuadrilátero a=abajo-izq, b=abajo-der, c=arriba-der, d=arriba-izq visto desde fuera.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var points: Array[Vector3] = [xf * a, xf * b, xf * c, xf * d]
	var normal := (points[1] - points[0]).cross(points[3] - points[0])
	if normal.length_squared() < 1e-12:
		normal = (points[2] - points[1]).cross(points[3] - points[1])
	normal = normal.normalized()
	for i in 4:
		_vertex(points[i], normal, _planar(points[i], normal), ao_low if i < 2 else ao_high)
	_quad_indices(_verts.size() - 4)


## Igual que quad pero con UV explícitas en metros (calles: x a lo ancho, y a lo largo).
func quad_uv(corners: Array[Vector3], uvs: Array[Vector2]) -> void:
	var a := xf * corners[0]
	var normal := (xf * corners[1] - a).cross(xf * corners[3] - a).normalized()
	for i in 4:
		_vertex(xf * corners[i], normal, uvs[i], ao_low if i < 2 else ao_high)
	_quad_indices(_verts.size() - 4)


func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var base := _verts.size()
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var normal := (pb - pa).cross(pc - pa).normalized()
	_vertex(pa, normal, _planar(pa, normal), ao_low)
	_vertex(pb, normal, _planar(pb, normal), ao_low)
	_vertex(pc, normal, _planar(pc, normal), ao_high)
	_indices.append_array([base, base + 2, base + 1])


## Caja con centro y tamaño. `skip`: caras que no se ven ("b" base, "t" techo,
## "n" -Z, "s" +Z, "w" -X, "e" +X).
func box(center: Vector3, size: Vector3, skip := "b") -> void:
	var l := center - size * 0.5
	var h := center + size * 0.5
	if not skip.contains("s"):
		quad(Vector3(l.x, l.y, h.z), Vector3(h.x, l.y, h.z), Vector3(h.x, h.y, h.z), Vector3(l.x, h.y, h.z))
	if not skip.contains("n"):
		quad(Vector3(h.x, l.y, l.z), Vector3(l.x, l.y, l.z), Vector3(l.x, h.y, l.z), Vector3(h.x, h.y, l.z))
	if not skip.contains("e"):
		quad(Vector3(h.x, l.y, h.z), Vector3(h.x, l.y, l.z), Vector3(h.x, h.y, l.z), Vector3(h.x, h.y, h.z))
	if not skip.contains("w"):
		quad(Vector3(l.x, l.y, l.z), Vector3(l.x, l.y, h.z), Vector3(l.x, h.y, h.z), Vector3(l.x, h.y, l.z))
	if not skip.contains("t"):
		quad(Vector3(l.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, l.z), Vector3(l.x, h.y, l.z))
	if not skip.contains("b"):
		quad(Vector3(l.x, l.y, l.z), Vector3(h.x, l.y, l.z), Vector3(h.x, l.y, h.z), Vector3(l.x, l.y, h.z))


## Viga recta entre dos puntos con sección rectangular (brazos inclinados, barandales).
## `up` orienta el canto; con `taper` la sección del extremo final se escala.
func beam(from: Vector3, to: Vector3, width: float, depth: float, up := Vector3.UP, taper := 1.0) -> void:
	var axis := (to - from).normalized()
	var side := axis.cross(up)
	if side.length_squared() < 1e-6:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized() * width * 0.5
	var lift := side.cross(axis).normalized() * depth * 0.5
	var a: Array[Vector3] = [from - side - lift, from + side - lift, from + side + lift, from - side + lift]
	var b: Array[Vector3] = []
	for i in 4:
		b.append(to + (a[i] - from) * taper)
	for i in 4:
		var j := (i + 1) % 4
		quad(a[j], a[i], b[i], b[j])
	quad(a[0], a[1], a[2], a[3])
	quad(b[1], b[0], b[3], b[2])


## Prisma vertical de planta poligonal (antihoraria vista desde arriba, en XZ).
func prism(plan: PackedVector2Array, y0: float, y1: float, cap := true) -> void:
	for i in plan.size():
		var p := plan[i]
		var q := plan[(i + 1) % plan.size()]
		quad(Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y))
	if cap:
		polygon(plan, y1)


## Tapa horizontal que mira hacia arriba.
func polygon(plan: PackedVector2Array, y: float) -> void:
	var order := Geometry2D.triangulate_polygon(plan)
	for i in range(0, order.size(), 3):
		var a := plan[order[i]]
		var b := plan[order[i + 1]]
		var c := plan[order[i + 2]]
		if (b - a).cross(c - a) > 0.0:
			var swap := b
			b = c
			c = swap
		tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


## Sólido de revolución: perfil (radio, altura) de abajo hacia arriba, normales suaves.
## Sirve para columnas, balaustres, cúpulas, postes y ruedas. `arc` en radianes.
func lathe(center: Vector3, profile: PackedVector2Array, sides := 12, arc := TAU, start := 0.0) -> void:
	var widest := 0.0
	for p in profile:
		widest = maxf(widest, p.x)
	for k in profile.size() - 1:
		var p := profile[k]
		var q := profile[k + 1]
		var slope := Vector2(q.y - p.y, p.x - q.x).normalized()
		var base := _verts.size()
		for i in sides + 1:
			var angle := start + arc * i / sides
			var dir := Vector3(cos(angle), 0.0, -sin(angle))
			var normal := (xf.basis * (dir * slope.x + Vector3.UP * slope.y)).normalized()
			var u := angle * widest
			_vertex(xf * (center + dir * p.x + Vector3.UP * p.y), normal, Vector2(u, -p.y), ao_low if k == 0 else ao_high)
			_vertex(xf * (center + dir * q.x + Vector3.UP * q.y), normal, Vector2(u, -q.y), ao_high)
		for i in sides:
			var v := base + i * 2
			_indices.append_array([v, v + 1, v + 2, v + 2, v + 1, v + 3])


## Vértice con normal suave propia. Devuelve su índice para `strip`.
func vertex(p: Vector3, normal: Vector3, uv: Vector2, ao := 1.0) -> int:
	_vertex(xf * p, (xf.basis * normal).normalized(), uv, ao)
	return _verts.size() - 1


## Cose dos hileras de `count` vértices seguidos hechos con `vertex`. La hilera `low` va
## abajo y ambas de izquierda a derecha vistas desde fuera.
func strip(low: int, high: int, count: int) -> void:
	for i in count - 1:
		_indices.append_array([low + i, high + i, low + i + 1, low + i + 1, high + i, high + i + 1])


## Copia otra malla de la fragua (o un arreglo de superficies) con una transformación.
func append(other: MeshForge, transform := Transform3D.IDENTITY) -> void:
	var base := _verts.size()
	var full := xf * transform
	for i in other._verts.size():
		_verts.append(full * other._verts[i])
		_normals.append((full.basis * other._normals[i]).normalized())
	_colors.append_array(other._colors)
	_uvs.append_array(other._uvs)
	_custom.append_array(other._custom)
	for index in other._indices:
		_indices.append(base + index)


func vertex_count() -> int:
	return _verts.size()


func is_empty() -> bool:
	return _indices.is_empty()


## Malla final sin material: quien la dibuja le pone el del corredor.
func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _indices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_CUSTOM0] = _custom
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, FORMAT)
	return mesh


## Proyección en metros: planta para suelos, (horizontal, -altura) para muros.
func _planar(p: Vector3, normal: Vector3) -> Vector2:
	if absf(normal.y) > FLAT_Y:
		return Vector2(p.x, p.z)
	return Vector2(p.dot(Vector3.UP.cross(normal).normalized()), -p.y)


func _vertex(p: Vector3, normal: Vector3, uv: Vector2, ao: float) -> void:
	_verts.append(p)
	_normals.append(normal)
	_colors.append(Color(tint.r, tint.g, tint.b, ao))
	_uvs.append(uv)
	_custom.append_array([_layer, _mode, _a, _b])


## Godot dibuja las caras en sentido horario.
func _quad_indices(base: int) -> void:
	_indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
