extends RefCounted
## Malecón de la presa El Rejón: paseo con barandal junto al agua, prados arbolados y palapas.
## Se repite por módulos a lo largo de z y cada módulo pertenece a la celda de su centro.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Dam := preload("res://scripts/corridor/ground/water_dam.gd")

const DESDE := 4652.0
const MODULO := 30.0
const CUANTOS := 20
const AGUA := -479.4
const CALLE := -434.0
const PRADO := Rect2(-467.0, -11.5, 15.0, 23.0)
const SETO := Rect2(-442.0, -11.5, 6.0, 23.0)
const PALAPA := -447.0
const TEJA := Color(0.72, 0.38, 0.28)


static func _centros(area: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in CUANTOS:
		var z := DESDE + (i + 0.5) * MODULO
		if area.has_point(Vector2(AGUA, z)):
			out.append(z)
	return out


static func build(f: Forge, area: Rect2, lod: int) -> void:
	if lod > 1:
		return
	for z: float in _centros(area):
		f.xf = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, z))
		Plaza.piso(f, Rect2(AGUA, -MODULO * 0.5, CALLE - AGUA, MODULO), lod, 7.5)
		_prado(f, PRADO, lod)
		_prado(f, SETO, lod)
		if _con_palapa(z):
			_palapa(f, lod)
		if lod == 0:
			_barandal(f)
	f.xf = Transform3D.IDENTITY


## Pasto a ras con guarnición; sobre él van los árboles del reparto.
static func _prado(f: Forge, r: Rect2, lod: int) -> void:
	if lod == 0:
		f.paint(Forge.Layer.CONCRETE, Color(0.86, 0.82, 0.74)).ambient(0.85, 1.0)
		C.pano(f, r.position.x, r.end.x, 0.15, 0.34, r.end.y)
		Plaza.losa(f, r, 0.34)
		f.quad(Vector3(r.position.x, 0.15, r.position.y), Vector3(r.position.x, 0.15, r.end.y), Vector3(r.position.x, 0.34, r.end.y), Vector3(r.position.x, 0.34, r.position.y))
		f.quad(Vector3(r.end.x, 0.15, r.end.y), Vector3(r.end.x, 0.15, r.position.y), Vector3(r.end.x, 0.34, r.position.y), Vector3(r.end.x, 0.34, r.end.y))
		f.quad(Vector3(r.end.x, 0.15, r.position.y), Vector3(r.position.x, 0.15, r.position.y), Vector3(r.position.x, 0.34, r.position.y), Vector3(r.end.x, 0.34, r.position.y))
	f.paint(Forge.Layer.DIRT, Plaza.CESPED).ambient(0.9, 1.0)
	Plaza.losa(f, r.grow(-0.3), 0.36)


static func _barandal(f: Forge) -> void:
	var previo := f.xf
	f.xf = previo * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(AGUA + 0.3, 0.0, 0.0))
	f.paint(Forge.Layer.CONCRETE, Color(0.86, 0.80, 0.70)).ambient(0.7, 1.0)
	f.box(Vector3(0.0, 0.3, 0.0), Vector3(MODULO, 0.35, 0.45), "bew")
	for i: int in 3:
		f.box(Vector3(-10.0 + i * 10.0, 0.75, 0.0), Vector3(0.5, 1.3, 0.5), "b")
	Dam._railing(f, -MODULO * 0.5, MODULO * 0.5, 0.45, 0.0)
	f.xf = previo


static func _con_palapa(z: float) -> bool:
	return int((z - DESDE) / MODULO) % 3 == 1


## Cenador de cuatro postes con techo de teja a cuatro aguas y mesa de concreto.
static func _palapa(f: Forge, lod: int) -> void:
	var c := Vector3(PALAPA, 0.0, 0.0)
	f.paint(Forge.Layer.SMOOTH, Color(0.36, 0.24, 0.16)).ambient(0.7, 1.0)
	for sx: float in [-1.8, 1.8]:
		for sz: float in [-1.8, 1.8]:
			f.box(c + Vector3(sx, 1.45, sz), Vector3(0.22, 2.6, 0.22), "bt")
	f.paint(Forge.Layer.STUCCO, TEJA).ambient(0.8, 1.0)
	var alero: Array[Vector3] = [Vector3(-2.5, 2.7, 2.5), Vector3(2.5, 2.7, 2.5), Vector3(2.5, 2.7, -2.5), Vector3(-2.5, 2.7, -2.5)]
	for i: int in 4:
		var a := c + alero[i]
		var b := c + alero[(i + 1) % 4]
		f.tri(a, b, c + Vector3(0.0, 4.1, 0.0))
		f.tri(b, a, c + Vector3(0.0, 3.9, 0.0))
	if lod == 0:
		f.paint(Forge.Layer.CONCRETE, Color(0.80, 0.78, 0.72)).ambient(0.7, 1.0)
		f.box(c + Vector3(0.0, 0.88, 0.0), Vector3(1.6, 0.1, 0.9), "")
		f.box(c + Vector3(0.0, 0.5, 0.0), Vector3(0.4, 0.68, 0.4), "bt")


## El barandal detiene al jugador y los prados suben un escalón corto.
static func boxes(out: PackedFloat32Array, area: Rect2) -> void:
	for z: float in _centros(area):
		var aqui := Vector2(0.0, z)
		Layout.push_box(out, Rect2(AGUA + 0.05, z - MODULO * 0.5, 0.5, MODULO), 1.35, 1.3)
		for prado: Rect2 in [PRADO, SETO]:
			Layout.push_box(out, Rect2(prado.position + aqui, prado.size), 0.36, 0.5)
		if _con_palapa(z):
			Layout.push_box(out, Rect2(PALAPA - 0.8, z - 0.45, 1.6, 0.9), 0.93, 0.9)


## Prop, x, z respecto del módulo, giro y altura del suelo.
static func siembra() -> Array[Array]:
	return [[&"farol_colonial", -469.0, -14.0, 0.0, 0.15], [&"farol_colonial", -450.0, 14.0, 0.0, 0.15],
		[&"banca", -470.0, -5.0, -PI * 0.5, 0.17], [&"banca", -470.0, 5.0, -PI * 0.5, 0.17], [&"bote", -469.5, 9.0, 0.0, 0.17],
		[&"encino_urbano", -462.0, -7.0, 0.8, 0.36], [&"encino_urbano", -456.0, 3.0, 2.1, 0.36], [&"palma", -463.0, 8.0, 0.4, 0.36],
		[&"encino_urbano", -439.0, -6.0, 1.7, 0.36], [&"palma", -439.0, 6.0, 0.0, 0.36]]


static func reparte(pon: Callable, area: Rect2) -> void:
	for z: float in _centros(area):
		for s: Array in siembra():
			pon.call(s[0], Vector3(s[1], s[4], z + s[2]), s[3] + (z if s[0] == &"encino_urbano" else 0.0))
