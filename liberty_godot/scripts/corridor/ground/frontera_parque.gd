extends RefCounted
## Parque ribereño de Juárez y patios de revisión secundaria de las dos aduanas. Prados con
## andadores, cancha y palapas, y tejabanes de inspección con autos y oficinas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")
const Malecon := preload("res://scripts/corridor/ground/malecon.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")

## Cuadros del parque: x, z de la esquina, y de cuántos prados consta a cada lado.
const PARQUES: Array[Array] = [[-698.0, -4652.0, 4, 4], [-476.0, -4652.0, 8, 4], [331.0, -4652.0, 1, 4], [382.0, -4652.0, 7, 4], [212.0, -4652.0, 2, 4], [-92.0, -4590.0, 1, 2],
	[66.0, -4556.0, 2, 2], [32.0, -4984.0, 1, 2], [-92.0, -4988.0, 1, 1]]
const CUADRO := 46.0
const ANDADOR := 4.0
const SENDA := Color(0.86, 0.76, 0.62)
## Patio: origen, giro, ancho, fondo y letreros. El patio crece hacia +Z de su marco.
const PATIOS: Array[Array] = [
	[Vector3(147.0, 0.15, -4888.0), PI, "SECONDARY INSPECTION", "U.S. PORT OF ENTRY"],
	[Vector3(259.0, 0.15, -4888.0), PI, "COMMERCIAL INSPECTION", "TRUCKS - EXIT TO STANTON ST"],
	[Vector3(128.0, 0.15, -4648.0), 0.0, "REVISIÓN SECUNDARIA", "ADUANA MÉXICO"],
]
const PATIO := Vector2(92.0, 88.0)
const TEJABAN := Vector3(64.0, 5.2, 13.0)
const CAJONES := 8


static func _prados(area: Rect2) -> Array[Array]:
	var out: Array[Array] = []
	for p: Array in PARQUES:
		for i: int in int(p[2]):
			for k: int in int(p[3]):
				var c := Vector2(p[0] + (i + 0.5) * CUADRO, p[1] + (k + 0.5) * CUADRO)
				if area.has_point(c):
					out.append([c, absi(roundi(c.x * 0.37 + c.y * 1.13)) % 5])
	return out


static func build(f: Forge, area: Rect2, lod: int) -> void:
	for p: Array in _prados(area):
		var c: Vector2 = p[0]
		f.xf = Transform3D(Basis.IDENTITY, Vector3(c.x, _suelo(c), c.y))
		_prado(f, p[1], lod)
	for patio: Array in PATIOS:
		if _es_mio(patio, area):
			f.xf = _marco(patio)
			_patio(f, patio, lod)
	f.xf = Transform3D.IDENTITY


## Las manzanas de la aduana ya traen losa de banqueta. Fuera de ellas manda el terreno.
static func _suelo(c: Vector2) -> float:
	return Map.CURB if c.x > -480.0 and c.x < 380.0 else 0.0


static func _marco(patio: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, patio[1]), patio[0])


static func _es_mio(patio: Array, area: Rect2) -> bool:
	var c := _marco(patio) * Vector3(0.0, 0.0, PATIO.y * 0.5)
	return area.has_point(Vector2(c.x, c.z))


static func _prado(f: Forge, tipo: int, lod: int) -> void:
	var medio := CUADRO * 0.5
	f.paint(Forge.Layer.SIDEWALK, SENDA).ambient(0.95, 0.95)
	C.encima(f, -medio, medio, 0.02, -medio, medio)
	f.paint(Forge.Layer.DIRT, Plaza.CESPED if tipo != 1 else Color(0.82, 0.70, 0.52))
	var r := Rect2(-medio, -medio, CUADRO, CUADRO).grow(-ANDADOR * 0.5)
	Plaza.losa(f, r, 0.05)
	if tipo == 1:
		_cancha(f, r.grow(-3.0), lod)
	elif tipo == 3:
		var previo := f.xf
		f.xf = previo * Transform3D(Basis.IDENTITY, Vector3(-Malecon.PALAPA, -0.1, 0.0))
		Malecon._palapa(f, lod)
		f.xf = previo


static func _cancha(f: Forge, r: Rect2, lod: int) -> void:
	if lod > 0:
		return
	f.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.92), Forge.Mode.PAINT)
	for x: float in [r.position.x, r.end.x]:
		C.encima(f, x - 0.06, x + 0.06, 0.07, r.position.y, r.end.y)
	for z: float in [r.position.y, 0.0, r.end.y]:
		C.encima(f, r.position.x, r.end.x, 0.07, z - 0.06, z + 0.06)
	f.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.95), Forge.Mode.METAL, 60, 120)
	for z: float in [r.position.y, r.end.y]:
		C.barra(f, Vector3(-2.5, 0.0, z), Vector3(-2.5, 2.2, z), 0.1)
		C.barra(f, Vector3(2.5, 0.0, z), Vector3(2.5, 2.2, z), 0.1)
		C.barra(f, Vector3(-2.5, 2.2, z), Vector3(2.5, 2.2, z), 0.1)


## Patio de asfalto, tejabán con ocho cajones y oficina de dos plantas al fondo.
static func _patio(f: Forge, patio: Array, lod: int) -> void:
	var medio := PATIO.x * 0.5
	Kit.suelo(f, [-medio, medio, 0.0, PATIO.y], 0.02, Forge.Layer.ASPHALT, Color(0.92, 0.92, 0.92))
	f.paint(Forge.Layer.CONCRETE, Color(0.82, 0.80, 0.75)).ambient(0.7, 1.0)
	f.box(Vector3(0.0, TEJABAN.y + 0.5, 24.0), Vector3(TEJABAN.x, 1.0, TEJABAN.z), "")
	for i: int in 5:
		for z: float in [19.5, 28.5]:
			f.box(Vector3(lerpf(-29.0, 29.0, i / 4.0), TEJABAN.y * 0.5, z), Vector3(0.45, TEJABAN.y, 0.45), "bt")
	var muro: Array = Kit.CAFE if patio[0].z < -4800.0 else [Forge.Layer.STUCCO, Color(0.92, 0.88, 0.78)]
	var e := Fachada.estilo(muro, Kit.PIEDRA, Color(0.25, 0.28, 0.3), Color(0.2, 0.22, 0.24), {"luz": 0.35})
	Kit.cuerpo(f, lod, {"caja": [-36.0, 20.0, 60.0, 78.0], "e": e, "pb": 4.2, "pisos": 1, "alto": 3.6, "crujia": 5.6, "vano": 2.6, "hoja": "corrediza"})
	if lod > 0:
		return
	Kit.equipos(f, [-36.0, 20.0, 60.0, 78.0], 7.8, muro)
	Kit.texto(f, Vector3(0.0, TEJABAN.y + 0.2, 17.44), PI, patio[2], 0.62, Color(0.08, 0.10, 0.14))
	Kit.texto(f, Vector3(-8.0, 8.1, 59.9), PI, patio[3], 0.7, Color(0.10, 0.12, 0.16))
	_marcas(f)


static func _marcas(f: Forge) -> void:
	f.paint(Forge.Layer.SMOOTH, Color(0.92, 0.90, 0.82), Forge.Mode.PAINT)
	for i: int in CAJONES + 1:
		var x := -28.0 + i * 7.0
		C.encima(f, x - 0.07, x + 0.07, 0.035, 18.5, 29.5)
	for i: int in 17:
		C.encima(f, -40.0 + i * 5.0 - 0.06, -40.0 + i * 5.0 + 0.06, 0.035, 44.0, 50.0)
	f.paint(Forge.Layer.SMOOTH, Color(0.66, 0.67, 0.68), Forge.Mode.METAL, 120, 120)
	for i: int in CAJONES:
		f.box(Vector3(-24.5 + i * 7.0, 0.5, 29.8), Vector3(3.0, 0.9, 0.7), "b")
	f.paint(Forge.Layer.SMOOTH, Color(1.0, 0.97, 0.90), Forge.Mode.LAMP, 0, 90)
	for i: int in CAJONES:
		C.debajo(f, -25.4 + i * 7.0, -23.6 + i * 7.0, TEJABAN.y - 0.02, 23.7, 24.3)


static func boxes(out: PackedFloat32Array, area: Rect2) -> void:
	for a: Array in _fila(area):
		Layout.push_box(out, Rect2(a[1].x - 0.9, a[1].z - 2.3, 1.8, 4.6), 1.7, 1.8)
	for patio: Array in PATIOS:
		if not _es_mio(patio, area):
			continue
		var marco := _marco(patio)
		var locales: Array[Rect2] = [Rect2(-36.0, 60.0, 56.0, 18.0)]
		for i: int in 5:
			for z: float in [19.5, 28.5]:
				locales.append(Rect2(lerpf(-29.0, 29.0, i / 4.0) - 0.25, z - 0.25, 0.5, 0.5))
		for r: Rect2 in locales:
			var c := marco * Vector3(r.get_center().x, 0.0, r.get_center().y)
			Layout.push_box(out, Rect2(Vector2(c.x, c.z) - r.size * 0.5, r.size), 9.0, 10.0)
		for a: Array in _autos():
			var p := marco * (a[1] as Vector3)
			Layout.push_box(out, Rect2(p.x - 0.9, p.z - 2.3, 1.8, 4.6), 1.6, 1.8)


## Autos del patio en su marco: prop, punto y giro.
static func _autos() -> Array[Array]:
	const TIPOS: Array[StringName] = [&"auto_sedan", &"auto_camioneta", &"auto_van"]
	var out: Array[Array] = []
	for i: int in [0, 1, 3, 4, 6]:
		out.append([TIPOS[i % 3], Vector3(-24.5 + i * 7.0, 0.02, 25.0), PI])
	for i: int in [0, 1, 2, 4, 5, 8, 9, 11, 13, 14]:
		out.append([TIPOS[(i * 2 + 1) % 3], Vector3(-37.5 + i * 5.0, 0.02, 47.0), PI if i % 2 == 0 else 0.0])
	return out


static func reparte(pon: Callable, area: Rect2) -> void:
	for a: Array in _fila(area):
		pon.call(a[0], a[1], a[2])
	for p: Array in _prados(area):
		var c: Vector2 = p[0]
		var y := _suelo(c) + 0.05
		pon.call(&"farol_colonial", Vector3(c.x - 21.5, y, c.y - 21.5), 0.0)
		pon.call(&"banca", Vector3(c.x, y, c.y - 20.2), PI)
		for i: int in (4 if p[1] == 1 else 7):
			var a := (i * 0.9 + c.x) if p[1] != 1 else (PI * 0.25 + i * PI * 0.5)
			var r := 26.5 if p[1] == 1 else lerpf(8.0, 18.5, Layout.chance(c.x + i, c.y))
			pon.call(&"mezquite" if i == 2 else &"encino_urbano", Vector3(c.x + cos(a) * r, y, c.y + sin(a) * r), a)
	for patio: Array in PATIOS:
		var marco := _marco(patio)
		for a: Array in _autos():
			pon.call(a[0], marco * (a[1] as Vector3), patio[1] + a[2])


## Fila de espera en los carriles laterales de cada aduana, fuera del trazo del tránsito vivo.
static func _fila(area: Rect2) -> Array[Array]:
	const TIPOS: Array[StringName] = [&"auto_sedan", &"auto_camioneta", &"auto_sedan", &"auto_van"]
	var out: Array[Array] = []
	for lado: float in [1.0, -1.0]:
		for i: int in 8:
			var z := (-4879.0 if lado > 0.0 else -4651.0) + lado * (i / 2) * 6.6
			var p := Vector3(lado * (14.7 if i % 2 == 0 else 20.6), 0.16, z)
			if area.has_point(Vector2(p.x, p.z)):
				out.append([TIPOS[(i * 3 + i / 4) % 4], p, 0.0 if lado > 0.0 else PI])
	return out
