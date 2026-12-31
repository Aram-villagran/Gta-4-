extends RefCounted
## Estadio de béisbol del centro: diamante, gradas en L con techo, fachada de ladrillo a la
## calle oriente, torres de luz, pizarra y barda del jardín. Lote de 193 por 283 m.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")

const HOME := Vector3(46.0, 0.2, 92.0)
const RADIO := 112.0
const FILAS := 13
const HUELLA := 0.9
const SUBE := 0.46
const PASTO: Array[Color] = [Color(0.27, 0.42, 0.17), Color(0.33, 0.49, 0.21)]
const ARCILLA := Color(0.72, 0.43, 0.28)
const FACHADA := [80.0, 96.0, -40.0, 116.0]
const SUR := [-60.0, 70.0, 126.0, 140.0]
const ACERO := Color(0.2, 0.26, 0.33)
const LUCES: Array[Vector3] = [Vector3(76, 0, -52), Vector3(-66, 0, 122), Vector3(-80, 0, 40), Vector3(-10, 0, -34), Vector3(76, 0, 124)]


static func build(f: F, lod: int) -> void:
	var e := Fachada.estilo(Kit.LADRILLO, Kit.PIEDRA, ACERO, ACERO, {"base": Kit.PIEDRA, "luz": 0.4})
	Kit.suelo(f, [-96.0, 96.0, -141.0, 141.0], 0.16, F.Layer.CONCRETE, Color(0.78, 0.72, 0.64))
	_campo(f, lod)
	_gradas(f, lod)
	Kit.cuerpo(f, lod, {"caja": FACHADA, "e": e, "pb": 5.0, "pisos": 2, "alto": 3.8, "crujia": 6.0, "vano": 3.6, "dintel": 3.0,
		"hoja": "fabrica", "perfil": Remates.TEXANA, "ciegas": [3]})
	Kit.cuerpo(f, lod, {"caja": SUR, "e": e, "pb": 5.0, "pisos": 1, "alto": 3.8, "crujia": 6.0, "vano": 3.6, "dintel": 3.0,
		"hoja": "fabrica", "perfil": Remates.TEXANA, "ciegas": [2]})
	_techo(f, lod)
	for p in LUCES:
		_torre_luz(f, p, lod)
	_pizarra(f)
	_barda(f, lod)
	if lod == 0:
		_acceso(f)


static func build_boxes() -> PackedFloat32Array:
	var out := Kit.caja(FACHADA, 13.0)
	out.append_array(Kit.caja(SUR, 9.6))
	for k in 3:
		var d := k * 4.2
		out.append_array(Kit.caja([65.0 + d, 80.0, -30.0, 111.0], 2.6 + k * 2.0))
		out.append_array(Kit.caja([-50.0, 80.0, 111.0 + d, 126.0], 2.6 + k * 2.0))
	for p in LUCES:
		out.append_array(Kit.caja([p.x - 0.7, p.x + 0.7, p.z - 0.7, p.z + 0.7], 20.0))
	for i in 8:
		var a := (i + 0.5) * PI * 0.5 / 8.0
		var c := HOME + Vector3(-cos(a), 0.0, -sin(a)) * RADIO
		out.append_array([c.x, 1.8, c.z, 22.2, 3.6, 0.5, PI * 0.5 - a])
	out.append_array(Kit.caja([-77.0, -49.0, -23.0, -20.0], 16.0))
	return out


static func anchors() -> Dictionary:
	var arboles := PackedFloat32Array()
	for i in 6:
		arboles.append_array([-80.0 + i * 26.0, -132.0, i * 1.1, -80.0 + i * 26.0, -70.0, i * 0.7])
	return {&"arbol": arboles, &"farol": PackedFloat32Array([-50.0, -100.0, 0.0, 0.0, -100.0, 0.0, 50.0, -100.0, 0.0]),
		&"banca": PackedFloat32Array([-40.0, -72.0, 0.0, 12.0, -72.0, 0.0])}


## Césped rayado en abanico, cuadro de arcilla, líneas de cal y bases.
static func _campo(f: F, lod: int) -> void:
	var n := 20 if lod == 0 else 6
	f.ambient(0.9, 1.0)
	for i in n:
		var a := i * PI * 0.5 / n
		var b := (i + 1) * PI * 0.5 / n
		var va := Vector3(-cos(a), 0.0, -sin(a))
		var vb := Vector3(-cos(b), 0.0, -sin(b))
		f.paint(F.Layer.DIRT, PASTO[i % 2])
		f.tri(HOME, HOME + vb * (RADIO - 4.0), HOME + va * (RADIO - 4.0))
		f.paint(F.Layer.DIRT, ARCILLA)
		f.quad(HOME + vb * (RADIO - 4.0), HOME + vb * RADIO, HOME + va * RADIO, HOME + va * (RADIO - 4.0))
	Kit.suelo(f, [HOME.x, 65.0, -20.0, 111.0], 0.19, F.Layer.DIRT, PASTO[0])
	Kit.suelo(f, [-66.0, HOME.x, HOME.z, 111.0], 0.19, F.Layer.DIRT, PASTO[0])
	if lod > 0:
		return
	var sube := Vector3(0.0, 0.012, 0.0)
	for i in 10:
		var a := i * PI * 0.05
		var b := (i + 1) * PI * 0.05
		var va := HOME + Vector3(-cos(a), 0.0, -sin(a)) * 40.0 + sube
		var vb := HOME + Vector3(-cos(b), 0.0, -sin(b)) * 40.0 + sube
		f.paint(F.Layer.DIRT, ARCILLA)
		f.tri(HOME + sube, vb, va)
	Kit.suelo(f, [HOME.x - 24.5, HOME.x - 3.0, HOME.z - 24.5, HOME.z - 3.0], 0.225, F.Layer.DIRT, PASTO[1])
	f.paint(F.Layer.DIRT, ARCILLA)
	f.lathe(HOME + Vector3(-13.0, 0.03, -13.0), PackedVector2Array([Vector2(2.7, 0.0), Vector2(0.6, 0.25), Vector2(0.0, 0.26)]), 14)
	f.lathe(HOME + Vector3(0.0, 0.0, 0.0), PackedVector2Array([Vector2(4.2, 0.03), Vector2(0.0, 0.035)]), 16)
	f.paint(F.Layer.SMOOTH, Color(0.95, 0.94, 0.9), F.Mode.PAINT)
	C.encima(f, HOME.x - RADIO, HOME.x, 0.245, HOME.z - 0.06, HOME.z + 0.06)
	C.encima(f, HOME.x - 0.06, HOME.x + 0.06, 0.245, HOME.z - RADIO, HOME.z)
	for p: Vector2 in [Vector2(-27.4, 0), Vector2(0, -27.4), Vector2(-27.4, -27.4), Vector2(-13, -13), Vector2(0, 0)]:
		f.box(HOME + Vector3(p.x, 0.08 if p.x != -13.0 else 0.32, p.y), Vector3(0.46, 0.1, 0.46))


## Dos alas de gradas y la esquina que las une, todas del mismo perfil escalonado.
static func _gradas(f: F, lod: int) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(65.0, 0.0, -30.0))
	_ala(f, 141.0, lod)
	f.xf = home * Transform3D(Basis(Vector3.UP, PI), Vector3(80.0, 0.0, 111.0))
	_ala(f, 130.0, lod)
	f.xf = home


## Grada recta de 0 a `largo` en x que sube hacia -Z.
static func _ala(f: F, largo: float, lod: int) -> void:
	f.paint(F.Layer.CONCRETE, Color(0.72, 0.68, 0.62))
	f.ambient(0.6, 0.9)
	C.pano(f, 0.0, largo, 0.0, 1.4, 0.0)
	var alto := 1.4 + FILAS * SUBE
	var hondo := FILAS * HUELLA
	f.quad(Vector3(0, 0, -hondo), Vector3.ZERO, Vector3(0, 1.4, 0), Vector3(0, alto, -hondo))
	f.quad(Vector3(largo, 0, 0), Vector3(largo, 0, -hondo), Vector3(largo, alto, -hondo), Vector3(largo, 1.4, 0))
	if lod > 0:
		f.paint(F.Layer.SMOOTH, Color(0.2, 0.3, 0.42))
		f.quad(Vector3(0, 1.4, 0), Vector3(largo, 1.4, 0), Vector3(largo, alto, -hondo), Vector3(0, alto, -hondo))
		return
	var tramos := roundi(largo / 12.0)
	for i in FILAS:
		var y := 1.4 + i * SUBE
		var z := -i * HUELLA
		f.paint(F.Layer.CONCRETE, Color(0.72, 0.68, 0.62))
		C.encima(f, 0.0, largo, y, z - HUELLA, z)
		C.pano(f, 0.0, largo, y, y + SUBE, z - HUELLA)
		for k in tramos:
			f.paint(F.Layer.SMOOTH, Color(0.16, 0.27, 0.42) if (k + i / 5) % 3 != 0 else Color(0.72, 0.27, 0.18))
			var x := largo * k / tramos
			C.saliente(f, x + 0.7, x + largo / tramos - 0.7, y + 0.3, y + 0.42, z - 0.8, z - 0.38, "t")
			C.pano(f, x + 0.7, x + largo / tramos - 0.7, y + 0.42, y + 0.8, z - 0.8)
	f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 120, 130)
	C.barra(f, Vector3(0.0, 2.3, 0.0), Vector3(largo, 2.3, 0.0), 0.08)


## Techo volado sobre la grada oriente y la sur con cerchas a la vista.
static func _techo(f: F, lod: int) -> void:
	var home := f.xf
	for v: Array in [[Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(66.0, 0.0, -34.0)), 154.0, 14.8], [Transform3D(Basis(Vector3.UP, PI), Vector3(80.0, 0.0, 113.0)), 134.0, 12.6]]:
		f.xf = home * v[0]
		var largo: float = v[1]
		var y: float = v[2]
		f.paint(F.Layer.CORRUGATED, Color(0.78, 0.78, 0.74))
		f.ambient(0.85, 1.0)
		f.quad(Vector3(0, y + 1.6, 0), Vector3(largo, y + 1.6, 0), Vector3(largo, y, -16.0), Vector3(0, y, -16.0))
		f.ambient(0.4, 0.55)
		f.quad(Vector3(0, y - 0.1, -16.0), Vector3(largo, y - 0.1, -16.0), Vector3(largo, y + 1.5, 0), Vector3(0, y + 1.5, 0))
		f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 120, 130)
		f.ambient(0.7, 1.0)
		C.pano(f, 0.0, largo, y + 1.0, y + 1.75, 0.05)
		if lod > 0:
			continue
		for i in floori(largo / 12.0) + 1:
			var x := minf(i * 12.0 + 0.3, largo - 0.3)
			C.barra(f, Vector3(x, 6.0, -11.6), Vector3(x, y + 0.4, -11.6), 0.32)
			C.barra(f, Vector3(x, y - 1.6, -11.6), Vector3(x, y + 1.3, -0.6), 0.2)
			C.barra(f, Vector3(x, y + 1.4, -0.4), Vector3(x, y - 0.1, -15.8), 0.2)
	f.xf = home


static func _torre_luz(f: F, p: Vector3, lod: int) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.7, 0.72, 0.72), F.Mode.METAL, 150, 120)
	f.ambient(0.8, 1.0)
	f.lathe(p, PackedVector2Array([Vector2(0.6, 0.0), Vector2(0.3, 32.0)]), 6 if lod == 0 else 3)
	var home := f.xf
	f.xf = home * Transform3D(Basis.IDENTITY, p + Vector3(0.0, 33.0, 0.0)) * Transform3D(Basis(Vector3.UP, atan2(HOME.x - 30.0 - p.x, HOME.z - 30.0 - p.z)), Vector3.ZERO)
	f.box(Vector3.ZERO, Vector3(6.4, 4.0, 0.3), "")
	if lod == 0:
		f.paint(F.Layer.SMOOTH, Color(1.0, 0.97, 0.88), F.Mode.LAMP, 0, 110)
		for x in 6:
			for y in 4:
				C.pano(f, -3.0 + x * 1.02, -2.2 + x * 1.02, -1.8 + y * 0.95, -1.1 + y * 0.95, 0.18)
	f.xf = home


## Pizarra tras el jardín central, con marcador y reloj.
static func _pizarra(f: F) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(-52.0, 0.0, -8.0) + Vector3(-9.0, 0.0, -9.0))
	f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 120, 140)
	f.ambient(0.7, 1.0)
	for x: float in [-10.0, 0.0, 10.0]:
		f.box(Vector3(x, 3.0, -0.6), Vector3(0.7, 6.0, 0.7))
	f.box(Vector3(0.0, 11.0, -0.5), Vector3(26.0, 10.0, 0.9), "")
	f.paint(F.Layer.SMOOTH, Color(0.05, 0.12, 0.09))
	C.pano(f, -12.4, 12.4, 6.6, 13.4, 0.0)
	f.xf = home * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(-61.0, 0.0, -17.0))
	Kit.texto(f, Vector3(-4.6, 14.0, 0.02), 0.0, "EL PASO", 1.5, Color(0.98, 0.8, 0.4), true)
	Kit.texto(f, Vector3(-11.4, 11.2, 0.02), 0.0, "VISITA 0 1 0 0 2 0", 1.0, Color(1.0, 0.86, 0.6), true)
	Kit.texto(f, Vector3(-11.4, 9.0, 0.02), 0.0, "LOCAL  2 0 1 0 0 1", 1.0, Color(1.0, 0.86, 0.6), true)
	f.xf = home


static func _barda(f: F, lod: int) -> void:
	var n := 24 if lod == 0 else 5
	f.ambient(0.75, 1.0)
	for i in n:
		var a := i * PI * 0.5 / n
		var b := (i + 1) * PI * 0.5 / n
		var pa := HOME + Vector3(-cos(a), 0.0, -sin(a)) * RADIO
		var pb := HOME + Vector3(-cos(b), 0.0, -sin(b)) * RADIO
		var y := Vector3(0.0, 3.4, 0.0)
		f.paint(F.Layer.SMOOTH, [Color(0.1, 0.24, 0.2), Color(0.12, 0.28, 0.23)][i % 2])
		f.quad(pa, pb, pb + y, pa + y)
		f.quad(pb, pa, pa + y, pb + y)
		f.paint(F.Layer.SMOOTH, Color(0.95, 0.76, 0.2))
		if lod == 0:
			f.beam(pa + y, pb + y, 0.2, 0.16)


## Explanada norte: entrada con letrero, taquillas y estacionamiento.
static func _acceso(f: F) -> void:
	Kit.suelo(f, [-90.0, 90.0, -128.0, -76.0], 0.175, F.Layer.ASPHALT, Color(0.9, 0.86, 0.8))
	f.paint(F.Layer.SMOOTH, Color(0.92, 0.9, 0.84), F.Mode.PAINT)
	for i in 60:
		for z: float in [-122.0, -84.0]:
			C.encima(f, -88.0 + i * 3.0, -87.88 + i * 3.0, 0.187, z - 2.6, z + 2.6)
	f.paint(F.Layer.BRICK_RED, Kit.LADRILLO[1])
	for x: float in [30.0, 38.0, 46.0, 54.0]:
		f.box(Vector3(x, 3.0, -46.0), Vector3(1.4, 6.0, 1.4))
	f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 120, 130)
	f.box(Vector3(42.0, 6.7, -46.0), Vector3(28.0, 1.5, 0.8), "")
	Kit.texto(f, Vector3(49.0, 6.35, -46.45), PI, "PARQUE DEL PASO", 0.9, Color(1.0, 0.82, 0.45), true)
	Kit.texto(f, Vector3(96.35, 11.0, 48.0), PI * 0.5, "ESTADIO", 1.6, Color(1.0, 0.82, 0.45), true)
