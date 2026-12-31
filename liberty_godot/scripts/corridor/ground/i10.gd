extends RefCounted
## Flanco poniente de El Paso: muro antirruido de la I-10, dos enlaces elevados que se cruzan
## a distinta altura y el patio de carga del ferrocarril.
## shortcut: los enlaces son escenografía sin rampa transitable, el grafo solo admite calles rectas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Vias := preload("res://scripts/corridor/pieces/ep_vias.gd")

const Z0 := -6890.0
const Z1 := -4905.0
const MURO_X := -438.0
const MURO := 4.4
const PANEL := 25.0
const MEDIO := 4.6
const PASO := 12.0
const VIAS: Array[float] = [-606.0, -611.5, -617.0, -622.5, -628.0]
const VAGON := 14.8
const TINTES: Array[Color] = [Color(0.45, 0.20, 0.15), Color(0.62, 0.42, 0.18), Color(0.22, 0.32, 0.42), Color(0.38, 0.40, 0.38), Color(0.30, 0.38, 0.26)]
## Eje de cada enlace en planta y altura. La curva se suaviza con Catmull-Rom.
const ENLACES: Array[Array] = [
	[Vector3(-452, 0.0, -5040), Vector3(-453, 0.3, -5080), Vector3(-458, 5.5, -5190), Vector3(-462, 9.0, -5330), Vector3(-466, 11.5, -5480),
		Vector3(-492, 14.0, -5610), Vector3(-566, 16.0, -5690), Vector3(-660, 17.0, -5720), Vector3(-752, 17.5, -5728), Vector3(-790, 17.5, -5730)],
	[Vector3(-790, 8.6, -5560), Vector3(-752, 8.6, -5562), Vector3(-660, 8.6, -5572), Vector3(-566, 8.6, -5615), Vector3(-500, 8.6, -5710),
		Vector3(-466, 8.4, -5840), Vector3(-458, 7.0, -5980), Vector3(-453, 3.0, -6090), Vector3(-452, 0.3, -6170), Vector3(-452, 0.0, -6200)],
]


static func build_cell(f: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	if area.position.x > -400.0 or area.position.y > Z1 or area.end.y < Z0:
		return
	f.xf = Transform3D.IDENTITY
	_muro(f, area, lod)
	for enlace: Array in ENLACES:
		var eje := _eje(enlace)
		for i: int in eje.size() - 1:
			var m := (eje[i] + eje[i + 1]) * 0.5
			if area.has_point(Vector2(m.x, m.z)):
				_tablero(f, eje, i, lod)
	if lod < 2:
		_patio(f, area, lod)
	f.ambient(1.0, 1.0)


static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var area := Map.cell_rect(cell)
	var t := _tramo(area)
	if t.y > t.x and area.has_point(Vector2(MURO_X, (t.x + t.y) * 0.5)):
		Layout.push_box(out, Rect2(MURO_X - 0.25, t.x, 0.5, t.y - t.x), MURO, MURO + 0.5)
	for enlace: Array in ENLACES:
		var eje := _eje(enlace)
		for i: int in eje.size() - 1:
			var p := eje[i]
			if not area.has_point(Vector2(p.x, p.z)):
				continue
			if p.y < 3.6:
				Layout.push_box(out, Rect2(p.x - MEDIO, p.z - PASO * 0.5, MEDIO * 2.0, PASO), p.y + 0.9, p.y + 1.4)
			elif _pila(i, p):
				Layout.push_box(out, Rect2(p.x - 1.1, p.z - 1.1, 2.2, 2.2), p.y - 1.0, p.y)
	for v: Vector3 in _vagones(area):
		Layout.push_box(out, Rect2(v.x - 1.5, v.y - 7.0, 3.0, 14.0), 4.5, 4.6)
	return out


static func _tramo(area: Rect2) -> Vector2:
	return Vector2(maxf(area.position.y, Z0), minf(area.end.y, Z1 - 100.0))


static func _eje(puntos: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in range(1, puntos.size() - 2):
		var a: Vector3 = puntos[i]
		var b: Vector3 = puntos[i + 1]
		var n := maxi(1, roundi(a.distance_to(b) / PASO))
		for k: int in n:
			out.append(a.cubic_interpolate(b, puntos[i - 1], puntos[i + 2], float(k) / n))
	out.append(puntos[puntos.size() - 2])
	return out


## Una pila cada tres tramos, salvo donde caería sobre las vías.
static func _pila(i: int, p: Vector3) -> bool:
	return i % 3 == 0 and not (p.x < -602.0 and p.x > -632.0)


static func _muro(f: Forge, area: Rect2, lod: int) -> void:
	var t := _tramo(area)
	if t.y <= t.x or not area.has_point(Vector2(MURO_X, (t.x + t.y) * 0.5)):
		return
	f.paint(Forge.Layer.CONCRETE, Color(0.86, 0.76, 0.64)).ambient(0.65, 1.0)
	f.box(Vector3(MURO_X, MURO * 0.5, (t.x + t.y) * 0.5), Vector3(0.3, MURO, t.y - t.x), "bns")
	if lod > 0:
		return
	for i: int in floori((t.y - t.x) / PANEL):
		var z := t.x + i * PANEL
		f.paint(Forge.Layer.CONCRETE, Color(0.72, 0.60, 0.50))
		f.box(Vector3(MURO_X, MURO * 0.5 + 0.2, z + 0.3), Vector3(0.6, MURO + 0.4, 0.6), "b")
		f.paint(Forge.Layer.CONCRETE, Color(0.74, 0.48, 0.36))
		# Relieve escalonado de los taludes de la ciudad, sin copiar ningún emblema.
		for k: int in 4:
			f.box(Vector3(MURO_X + 0.17, 0.5 + k * 0.7, z + PANEL * 0.5), Vector3(0.1, 0.62, 18.0 - k * 4.6), "bw")


static func _tablero(f: Forge, eje: PackedVector3Array, i: int, lod: int) -> void:
	var a := eje[i]
	var b := eje[i + 1]
	var la := _lado(eje, i) * MEDIO
	var lb := _lado(eje, i + 1) * MEDIO
	f.paint(Forge.Layer.ASPHALT, Color(0.86, 0.86, 0.86)).ambient(1.0, 1.0)
	f.quad(a - la, a + la, b + lb, b - lb)
	f.paint(Forge.Layer.CONCRETE, Color(0.82, 0.79, 0.73)).ambient(0.7, 1.0)
	var grueso := Vector3.DOWN * (a.y + 0.6 if a.y < 3.6 else 1.5)
	if a.y >= 3.6:
		f.quad(b - lb + grueso, b + lb + grueso, a + la + grueso, a - la + grueso)
	var pretil := Vector3.UP * 0.95
	f.quad(a + la + grueso, b + lb + grueso, b + lb + pretil, a + la + pretil)
	f.quad(b - lb + grueso, a - la + grueso, a - la + pretil, b - lb + pretil)
	f.quad(b + lb * 0.95, a + la * 0.95, a + la * 0.95 + pretil, b + lb * 0.95 + pretil)
	f.quad(a - la * 0.95, b - lb * 0.95, b - lb * 0.95 + pretil, a - la * 0.95 + pretil)
	if a.y >= 3.6 and _pila(i, a) and lod < 2:
		_columna(f, a, la, lod)


static func _lado(eje: PackedVector3Array, i: int) -> Vector3:
	var d := eje[mini(i + 1, eje.size() - 1)] - eje[maxi(i - 1, 0)]
	return Vector3(-d.z, 0.0, d.x).normalized()


static func _columna(f: Forge, p: Vector3, lado: Vector3, lod: int) -> void:
	var piso := Shape.height(p.x, p.z) - 0.5
	f.paint(Forge.Layer.CONCRETE, Color(0.80, 0.70, 0.58)).ambient(0.6, 0.95)
	var alto := p.y - 2.6
	f.lathe(Vector3(p.x, piso, p.z), PackedVector2Array([Vector2(0.95, 0.0), Vector2(0.95, alto - piso)]), 10 if lod == 0 else 5)
	f.beam(p - lado * 0.86 + Vector3.DOWN * 2.1, p + lado * 0.86 + Vector3.DOWN * 2.1, 1.7, 1.2, Vector3.UP)


## Centros (x, z, tipo) de los vagones del patio, en cortes con huecos entre ellos.
static func _vagones(area: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k: int in VIAS.size():
		if VIAS[k] < area.position.x or VIAS[k] >= area.end.x:
			continue
		for i: int in floori((Z1 - Z0 - 60.0) / VAGON):
			var z := Z0 + 40.0 + i * VAGON
			if z >= area.position.y and z < area.end.y and Layout.chance(floorf(i / 7.0) * 3.7, VIAS[k]) < 0.42:
				out.append(Vector3(VIAS[k], z, k + i))
	return out


static func _patio(f: Forge, area: Rect2, lod: int) -> void:
	var a := maxf(area.position.y, Z0)
	var b := minf(area.end.y, Z1)
	if area.position.x > VIAS[0] or area.end.x < VIAS[0] or b <= a:
		return
	for x: float in VIAS:
		Vias.via(f, x, a, b, lod)
	for v: Vector3 in _vagones(area):
		var n := int(v.z)
		Vias.vagon(f, v.x, v.y, n % 2, TINTES[absi(n * 7 + n / 3) % TINTES.size()], lod)
