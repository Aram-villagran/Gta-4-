extends RefCounted
## La línea, fuera de los puentes. Lado de El Paso: camino de vigilancia, valla de acero,
## franja rastreada y torres de luz. Lado de Juárez: malecón arbolado y bardas pintadas.
## Todo corre a lo largo de x y cada tramo pertenece a la celda de su centro.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")
const Dam := preload("res://scripts/corridor/ground/water_dam.gd")
const Cauce := preload("res://scripts/corridor/ground/water_channel.gd")
const Mural := preload("res://scripts/corridor/lots/mural.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Parque := preload("res://scripts/corridor/ground/frontera_parque.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Valla := preload("res://scripts/corridor/props/frontera_props.gd")

const VALLA_Z := -4845.0
const LIMITE := 745.0
## Donde pasan los puentes la valla se abre: centro y media abertura.
const PASOS: Array[Vector2] = [Vector2(0.0, 25.0), Vector2(200.0, 10.0)]
const MODULO := 25.0
const AGUA_Z := -4689.4
const FONDO_Z := -4655.0
## Piso corrido del malecón: del parque poniente a la aduana, al puente y al oriente.
const TRAMOS: Array[Vector2] = [Vector2(-700.0, -28.0), Vector2(62.0, 189.0), Vector2(211.0, 700.0)]
const PRADO := Rect2(-10.5, -4673.0, 21.0, 9.0)
## Detrás de estos tramos hay manzanas o patios: ahí va la barda pintada.
const BARDAS: Array[Vector2] = [Vector2(-420.0, -100.0), Vector2(75.0, 175.0), Vector2(225.0, 325.0)]
const BARDA := 3.2
const GRAVA := Color(0.80, 0.77, 0.70)
const RASTRA := Color(0.80, 0.80, 0.76)


static func build_cell(f: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	f.xf = Transform3D.IDENTITY
	_caminos(f, area)
	if lod > 0:
		_valla_lejana(f, area, lod)
	if lod < 2:
		_malecon(f, area, lod)
		Parque.build(f, area, lod)
	f.xf = Transform3D.IDENTITY


static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var area := Map.cell_rect(cell)
	if _toca(area, VALLA_Z):
		for t: Vector2 in _abiertos(area):
			Layout.push_box(out, Rect2(t.x, VALLA_Z - 0.2, t.y - t.x, 0.4), 5.6, 6.6)
	for x: float in _torres(area):
		Layout.push_box(out, Rect2(x - 0.4, VALLA_Z - 14.4, 0.8, 0.8), 6.0, 7.0)
	if _toca(area, AGUA_Z):
		for t: Vector2 in TRAMOS:
			var r := _corte(t, area)
			if r.y > r.x:
				Layout.push_box(out, Rect2(r.x, AGUA_Z, r.y - r.x, FONDO_Z - AGUA_Z), Map.CURB, 0.6)
				Layout.push_box(out, Rect2(r.x, AGUA_Z, r.y - r.x, 0.4), 1.4, 1.6)
	for x: float in _centros(area):
		Layout.push_box(out, Rect2(PRADO.position + Vector2(x, 0.0), PRADO.size), 0.36, 0.5)
		if _con_barda(x):
			Layout.push_box(out, Rect2(x - MODULO * 0.5, FONDO_Z - 0.2, MODULO, 0.4), BARDA, BARDA + 0.5)
	Parque.boxes(out, area)
	return out


static func _toca(area: Rect2, z: float) -> bool:
	return z >= area.position.y and z < area.end.y


static func _corte(t: Vector2, area: Rect2) -> Vector2:
	return Vector2(maxf(t.x, area.position.x), minf(t.y, area.end.x))


## Tramos de valla dentro de la celda, sin las aberturas de los puentes.
static func _abiertos(area: Rect2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var x := -LIMITE
	for paso: Vector2 in PASOS + [Vector2(LIMITE, 0.0)]:
		var t := _corte(Vector2(x, paso.x - paso.y), area)
		if t.y > t.x:
			out.append(t)
		x = paso.x + paso.y
	return out


static func _torres(area: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in 20:
		var x := -712.5 + i * 75.0
		if area.has_point(Vector2(x, VALLA_Z)):
			out.append(x)
	return out


## Bordo con camino de grava al sur de la valla, camino de patrulla y franja rastreada al norte.
static func _caminos(f: Forge, area: Rect2) -> void:
	if not _toca(area, VALLA_Z):
		return
	for paso: Array in [[-4841.0, -4832.5, Forge.Layer.CONCRETE, GRAVA], [-4857.0, -4848.0, Forge.Layer.CONCRETE, GRAVA.darkened(0.08)],
			[-4878.5, -4862.0, Forge.Layer.SAND, RASTRA]]:
		var norte: bool = paso[0] < VALLA_Z
		for t: Vector2 in _abiertos(area):
			var r := _corte(t, Rect2(-700.0, 0.0, 1400.0, 0.0))
			if norte and r.y < 0.0:
				r.y = minf(r.y, -58.0)
			Kit.suelo(f, [r.x, r.y, paso[0], paso[1]], 0.035, paso[2], paso[3])
			f.paint(Forge.Layer.DIRT, Color(0.58, 0.50, 0.40))
			var eje: float = (paso[0] + paso[1]) * 0.5
			for lado: float in [-1.0, 1.0]:
				C.encima(f, r.x, r.y, 0.045, eje + lado * 0.95 - 0.28, eje + lado * 0.95 + 0.28)


## Fuera del alcance de los props la valla es una pantalla corrida con su placa clara.
static func _valla_lejana(f: Forge, area: Rect2, lod: int) -> void:
	if not _toca(area, VALLA_Z):
		return
	for t: Vector2 in _abiertos(area):
		f.paint(Forge.Layer.SMOOTH, Valla.OXIDO, Forge.Mode.METAL, 40, 205).ambient(0.6, 1.0)
		var medio := Vector3((t.x + t.y) * 0.5, 2.3, VALLA_Z)
		f.box(medio, Vector3(t.y - t.x, 4.4, 0.06), "btew")
		if lod == 1:
			f.paint(Forge.Layer.SMOOTH, Valla.OXIDO.lightened(0.1), Forge.Mode.METAL, 40, 190)
			f.box(medio + Vector3.UP * 2.65, Vector3(t.y - t.x, 0.9, 0.06), "btew")


static func _centros(area: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in 56:
		var x := -LIMITE + 45.0 + (i + 0.5) * MODULO
		var dentro := TRAMOS.any(func(t: Vector2) -> bool: return x - MODULO * 0.5 >= t.x and x + MODULO * 0.5 <= t.y)
		if dentro and area.has_point(Vector2(x, AGUA_Z)):
			out.append(x)
	return out


static func _con_barda(x: float) -> bool:
	return BARDAS.any(func(t: Vector2) -> bool: return x > t.x and x < t.y)


static func _malecon(f: Forge, area: Rect2, lod: int) -> void:
	if not _toca(area, AGUA_Z):
		return
	for t: Vector2 in TRAMOS:
		var r := _corte(t, area)
		if r.y <= r.x:
			continue
		Plaza.piso(f, Rect2(r.x, AGUA_Z, r.y - r.x, FONDO_Z - AGUA_Z), lod, 8.0)
		f.paint(Forge.Layer.CONCRETE, Color(0.86, 0.80, 0.70)).ambient(0.7, 1.0)
		f.box(Vector3((r.x + r.y) * 0.5, 0.3, AGUA_Z + 0.2), Vector3(r.y - r.x, 0.35, 0.4), "bew")
		if lod == 0:
			Dam._railing(f, r.x, r.y, 0.45, AGUA_Z + 0.2)
	for x: float in _centros(area):
		f.xf = Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.0))
		_prado(f, lod)
		if _con_barda(x):
			_barda(f, roundi(x), lod)
	f.xf = Transform3D.IDENTITY


static func _prado(f: Forge, lod: int) -> void:
	var c := PRADO.get_center()
	if lod == 0:
		f.paint(Forge.Layer.CONCRETE, Color(0.86, 0.82, 0.74)).ambient(0.8, 1.0)
		f.box(Vector3(c.x, 0.25, c.y), Vector3(PRADO.size.x, 0.2, PRADO.size.y), "b")
	f.paint(Forge.Layer.DIRT, Plaza.CESPED).ambient(0.9, 1.0)
	Plaza.losa(f, PRADO.grow(-0.3), 0.37)


## Barda encalada con machones y albardilla: mural del lado del río y color del otro.
static func _barda(f: Forge, x: int, lod: int) -> void:
	const TINTES: Array[Color] = [Color(0.90, 0.62, 0.32), Color(0.40, 0.66, 0.66), Color(0.88, 0.80, 0.62), Color(0.80, 0.42, 0.40)]
	var previo := f.xf
	var medio := MODULO * 0.5
	f.paint(Forge.Layer.STUCCO, TINTES[absi(x / 25) % TINTES.size()]).ambient(0.7, 1.0)
	f.box(Vector3(0.0, BARDA * 0.5, FONDO_Z), Vector3(MODULO, BARDA, 0.24), "bew")
	if lod == 0:
		f.paint(Forge.Layer.CONCRETE, Color(0.84, 0.82, 0.76))
		f.box(Vector3(0.0, BARDA + 0.06, FONDO_Z), Vector3(MODULO, 0.12, 0.42), "ew")
		for k: int in 3:
			f.box(Vector3(-medio + k * MODULO / 3.0, BARDA * 0.5, FONDO_Z), Vector3(0.36, BARDA, 0.44), "bt")
	f.xf = previo * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, FONDO_Z - 0.13))
	if lod == 0 and absi(x / 25) % 2 == 0:
		Mural.pinta(f, -medio + 0.5, medio - 0.5, 0.25, BARDA - 0.1, 0.0, x / 50)
	f.xf = previo


## Props de la línea: valla, torres, carrizo del cauce, malecón y parque.
static func reparte(pon: Callable, area: Rect2) -> void:
	var n := roundi(LIMITE * 2.0 / Valla.TRAMO)
	for i: int in n:
		var x := -LIMITE + (i + 0.5) * Valla.TRAMO
		if PASOS.all(func(p: Vector2) -> bool: return absf(x - p.x) >= p.y):
			pon.call(&"valla_tramo", Vector3(x, Shape.height(x, VALLA_Z), VALLA_Z), 0.0)
	for x: float in _torres(area):
		pon.call(&"torre_luz", Vector3(x, 0.0, VALLA_Z - 14.0), 0.0)
	for x: float in _centros(area):
		for s: Array in _siembra(x):
			pon.call(s[0], Vector3(x + s[1], s[3], s[2]), s[4])
	_carrizo(pon, area)
	Parque.reparte(pon, area)


## Prop, x del módulo, z, altura del suelo y giro.
static func _siembra(x: float) -> Array[Array]:
	return [[&"farol_colonial", -12.0, -4686.5, 0.15, 0.0], [&"farol_colonial", 0.0, -4660.0, 0.15, 0.0],
		[&"banca", -5.0, -4675.0, 0.17, PI], [&"banca", 5.0, -4675.0, 0.17, PI], [&"banca", 0.0, -4685.5, 0.17, PI], [&"bote", 9.0, -4675.0, 0.17, 0.0],
		[&"palma", -6.0, -4681.0, 0.15, x], [&"palma", 6.0, -4681.0, 0.15, x + 2.0], [&"palma", 0.0, -4668.5, 0.36, x],
		[&"gobernadora", -3.5, -4666.0, 0.36, x], [&"gobernadora", 3.0, -4670.5, 0.36, x * 2.0], [&"gobernadora", 9.0, -4665.5, 0.36, x * 3.0],
		[&"encino_urbano", -7.0, -4667.0, 0.36, x * 1.7], [&"encino_urbano", 7.0, -4669.0, 0.36, x * 0.6]]


## Carrizo en las dos orillas del hilo de agua. La poza bajo los puentes queda despejada.
static func _carrizo(pon: Callable, area: Rect2) -> void:
	for i: int in 420:
		var x := -LIMITE + i * LIMITE / 210.0
		if absf(x) < 82.0 or x < area.position.x or x >= area.end.x:
			continue
		var azar := Layout.chance(x, 3.0)
		if azar > 0.72:
			continue
		var lado := -1.0 if i % 2 == 0 else 1.0
		var off := 70.0 + lado * lerpf(5.5, 13.0, azar * azar * 2.0)
		pon.call(&"carrizo", Vector3(x, Cauce.bed(x, off) - 0.05, Map.CHANNEL.position.y + off), azar * 40.0)
