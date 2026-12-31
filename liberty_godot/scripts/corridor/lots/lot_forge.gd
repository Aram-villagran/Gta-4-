extends RefCounted
## Edificios genéricos de una celda: recorre sus manzanas libres y levanta cada predio con
## la familia de su ciudad. Coordenadas de mundo, igual que las calles.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Lejano := preload("res://scripts/corridor/lots/lejano.gd")
const Reparto := preload("res://scripts/corridor/lots/reparto.gd")
const PISO := Reparto.PISO


static func build_cell(forge: F, cell: Vector2i, lod: int) -> void:
	for m: Dictionary in Blocks.in_cell(cell):
		if m["reserved"]:
			continue
		var lotes := Reparto.predios(m)
		if lod == 0:
			_suelo(forge, m)
			for l: Dictionary in lotes:
				Reparto.familia(l).construye(forge, l)
			_corazon(forge, m)
		else:
			_lejos(forge, m, lotes, lod)
	forge.xf = Transform3D.IDENTITY


## Tramos de 7: centro xyz, tamaño xyz y giro. Una caja por edificio más la losa de cada
## manzana, que es el piso de baldíos y estacionamientos.
static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for m: Dictionary in Blocks.in_cell(cell):
		if m["reserved"]:
			continue
		var r: Rect2 = m["lot"]
		var c := r.get_center()
		out.append_array([c.x, PISO * 0.5, c.y, r.size.x, PISO, r.size.y, 0.0])
		for l: Dictionary in Reparto.predios(m):
			var xf: Transform3D = l["xf"]
			for q: Array in l["cajas"]:
				_caja(out, xf, q)
		for n: Array in _naves(m):
			_caja(out, n[0], [0.0, n[1], 0.0, -n[2], 7.5])
	return out


static func _caja(out: PackedFloat32Array, xf: Transform3D, q: Array) -> void:
	var p := xf * Vector3((q[0] + q[1]) * 0.5, q[4] * 0.5, (q[2] + q[3]) * 0.5)
	out.append_array([p.x, p.y, p.z, q[1] - q[0], q[4], q[2] - q[3], xf.basis.get_euler().y])


## Losa de la manzana a nivel de banqueta, con canto en los lados que no dan a la calle.
static func _suelo(f: F, m: Dictionary) -> void:
	var r: Rect2 = m["lot"]
	f.xf = Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0.0, r.end.y))
	f.paint(F.Layer.CONCRETE, Color(0.72, 0.68, 0.62))
	f.ambient(0.8, 0.8)
	C.encima(f, 0.0, r.size.x, PISO, -r.size.y, 0.0)
	var base := f.xf
	for lado: Array in [[Blocks.S, C.FRENTE], [Blocks.E, C.DERECHA], [Blocks.N, C.ATRAS], [Blocks.W, C.IZQUIERDA]]:
		if m["sides"] & lado[0] and not is_equal_approx(r.get_area(), (m["curb"] as Rect2).get_area()):
			continue
		f.xf = C.cara(base, r.size.x, r.size.y, lado[1])
		C.pano(f, 0.0, r.size.x if lado[1] % 2 == 0 else r.size.y, 0.0, PISO, 0.0)
	f.xf = Transform3D.IDENTITY


## Corazón de las manzanas anchas: estacionamiento y naves de segunda fila.
static func _corazon(f: F, m: Dictionary) -> void:
	var p := Reparto.patio(m)
	if m["curb"].end.y <= Reparto.SUNSET_Z:
		_traspatios(f, p)
		return
	if minf(p.size.x, p.size.y) < 40.0:
		return
	f.xf = Transform3D(Basis.IDENTITY, Vector3(p.position.x, PISO, p.end.y))
	Baldio.cajones(f, 4.0, p.size.x * 0.4, -p.size.y + 4.0, -4.0)
	for n: Array in _naves(m):
		f.xf = n[0]
		Baldio.nave(f, [F.Layer.CORRUGATED, n[3]], n[1], n[2], 5.5, 7.5)
	f.xf = Transform3D.IDENTITY


## Sunset Heights: detrás de las casas hay césped y bardas de madera, no naves.
static func _traspatios(f: F, p: Rect2) -> void:
	if minf(p.size.x, p.size.y) < 8.0:
		return
	f.xf = Transform3D(Basis.IDENTITY, Vector3(p.position.x, PISO, p.end.y))
	f.paint(F.Layer.DIRT, Color(0.62, 0.8, 0.42)).ambient(0.9, 0.9)
	C.encima(f, 1.0, p.size.x - 1.0, 0.03, 1.0 - p.size.y, -1.0)
	f.paint(F.Layer.SMOOTH, Color(0.46, 0.34, 0.24)).ambient(0.6, 1.0)
	var n := maxi(1, floori(p.size.y / 16.0))
	for i in n + 1:
		f.box(Vector3(p.size.x * 0.5, 0.9, -1.0 - i * (p.size.y - 2.0) / n), Vector3(p.size.x - 2.0, 1.8, 0.08))
	f.xf = Transform3D.IDENTITY


## [marco, ancho, fondo, color] de las naves del corazón de la manzana.
static func _naves(m: Dictionary) -> Array[Array]:
	var p := Reparto.patio(m)
	var out: Array[Array] = []
	if minf(p.size.x, p.size.y) < 40.0 or m["curb"].end.y <= Reparto.SUNSET_Z:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = m["seed"] + 7
	var x := p.position.x + p.size.x * 0.46
	while x + 20.0 < p.end.x - 4.0:
		var ancho := rng.randf_range(16.0, 20.0)
		var fondo := rng.randf_range(0.55, 0.8) * p.size.y
		var gris := Color(0.72, 0.74, 0.76).lerp(Color(0.62, 0.42, 0.32), rng.randf() * 0.7)
		out.append([Transform3D(Basis.IDENTITY, Vector3(x, PISO, p.end.y - 6.0)), ancho, fondo, gris])
		x += ancho + 5.0
	return out


static func _lejos(f: F, m: Dictionary, lotes: Array[Dictionary], lod: int) -> void:
	var lista := Reparto.tramos(m)
	for i in lista.size():
		var alto := 0.0
		var suyos := lotes.filter(func(l: Dictionary) -> bool: return l["tramo"] == i)
		for l: Dictionary in suyos:
			alto += l["h"] * l["ancho"] / lista[i]["largo"]
			if lod == 1:
				Lejano.predio(f, l)
		if lod == 2:
			Lejano.tira(f, lista[i], maxf(alto, 4.0), suyos[0].get("e", {}).get("muro", [F.Layer.STUCCO, Color(0.8, 0.7, 0.58)]))
	if lod == 1:
		_suelo(f, m)
