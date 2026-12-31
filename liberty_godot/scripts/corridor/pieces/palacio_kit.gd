extends RefCounted
## Cuerpo de palacio: rectángulo de varios pisos con arcos o balcones, cornisas, pretil y
## patio transitable por un zaguán. Lo comparten los edificios públicos de Chihuahua.
## Cada piso es {alto, tipo, y según el tipo: r y arranque, o vano, antepecho y dintel}.
## Tipos: "arco" (vano de medio punto), "portal" (galería honda) y "balcon" (vano recto).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Lejano := preload("res://scripts/corridor/lots/lejano.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const PRETIL := 1.1
const LOSA := Color(0.60, 0.57, 0.53)


## Edificio completo. `d`: ancho, fondo, pisos, crujia, y opcionales patio (Vector2),
## paso (crujía abierta al patio, de lado a lado) y torres (remate en las esquinas).
static func edificio(f: F, centro: Transform3D, d: Dictionary, e: Dictionary, lod: int) -> void:
	var talla := Vector2(d["ancho"], d["fondo"])
	var patio: Vector2 = d.get("patio", Vector2.ZERO)
	var alto := altura(d)
	for lado in 4:
		f.xf = muro_xf(centro, talla, lado, 1.0)
		var w := talla.x if lado % 2 == 0 else talla.y
		if lod > 0:
			_lejos(f, w, alto, e, lod)
			continue
		var paso := (talla.y - patio.y) * 0.5 if d.get("paso", false) and lado == 0 else 0.0
		muro(f, w, d, e, 1.0, paso, lado == 0)
	if patio.x > 0.0 and lod == 0:
		for lado in 4:
			f.xf = muro_xf(centro, patio, lado, -1.0)
			muro(f, patio.x if lado % 2 == 0 else patio.y, d, e, -1.0, -1.0 if d.get("paso", false) and lado == 2 else 0.0, false)
	f.xf = centro
	_azotea(f, talla, patio if lod < 2 else Vector2.ZERO, alto, e, lod)
	f.xf = Transform3D.IDENTITY


static func altura(d: Dictionary) -> float:
	var y := 0.0
	for p: Dictionary in d["pisos"]:
		y += p["alto"]
	return y


## Marco de una cara: x de 0 a su ancho, mirando hacia fuera (`hacia` 1) o al patio (-1).
static func muro_xf(centro: Transform3D, talla: Vector2, lado: int, hacia: float) -> Transform3D:
	var w := talla.x if lado % 2 == 0 else talla.y
	var h := talla.y if lado % 2 == 0 else talla.x
	return centro * Transform3D(Basis(Vector3.UP, lado * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5, 0.0, hacia * h * 0.5))


## `paso` > 0 abre la crujía central a esa hondura, -1 la deja sin fondo (lado del patio).
static func muro(f: F, w: float, d: Dictionary, e: Dictionary, esquina: float, paso: float, noble: bool) -> void:
	# Las caras secundarias llevan crujías más anchas para no gastar vértices donde no luce.
	var n := maxi(1, roundi(w / float(d["crujia"] if noble else d.get("crujia_atras", d["crujia"]))))
	n += 1 - n % 2
	var paso_x := w / n
	var y := 0.0
	var pisos: Array = d["pisos"]
	for k in pisos.size():
		var p: Dictionary = pisos[k]
		if p["tipo"] == &"portal":
			_galeria(f, e, w, y, p, n, paso if k == 0 else 0.0)
		for i in n:
			var abierto := paso if k == 0 and i == n / 2 else 0.0
			crujia(f, e, i * paso_x, (i + 1) * paso_x, y, p, abierto, noble, i + k * 31)
		y += p["alto"]
		if k < pisos.size() - 1:
			C.pinta(f, e["adorno"])
			f.ambient(0.75, 1.0)
			C.moldura(f, w, y - 0.45, PackedVector2Array([Vector2(0, 0), Vector2(0.14, 0.05), Vector2(0.2, 0.3), Vector2(0.32, 0.36), Vector2(0.32, 0.5), Vector2(0, 0.56)]), esquina, esquina)
	if noble:
		for i in n + 1:
			Fachada.pilastra(f, e["adorno"], clampf(i * paso_x, 0.35, w - 0.35), 0.0, y - 0.9, 0.66, 0.2)
	_corona(f, w, y, e, esquina)


static func crujia(f: F, e: Dictionary, x0: float, x1: float, y0: float, p: Dictionary, paso: float, noble: bool, semilla: int) -> void:
	if p["tipo"] == &"balcon" and paso == 0.0:
		_balcon(f, e, x0, x1, y0, p, noble, semilla)
		return
	var eje := (x0 + x1) * 0.5
	# Un piso de vanos rectos abre su zaguán con arco.
	var r: float = p.get("r", 1.5)
	var arranque: float = y0 + p.get("arranque", 2.6)
	var hondo := 0.45
	if p["tipo"] == &"portal":
		hondo = 0.7
	if paso > 0.0:
		hondo = paso
	C.pinta(f, e["base"])
	f.ambient(0.72, 1.0)
	C.pano(f, x0, eje - r, y0, arranque, 0.0)
	C.pano(f, eje + r, x1, y0, arranque, 0.0)
	f.ambient(0.5, 0.7)
	C.canto_der(f, eje - r, y0, arranque, -hondo, 0.0)
	C.canto_izq(f, eje + r, y0, arranque, -hondo, 0.0)
	Vanos.arco(f, e, x0, x1, arranque, y0 + p["alto"], r, hondo, 6 if noble else 5)
	C.pinta(f, e["adorno"])
	for lado: float in ([-1.0, 1.0] if noble else []):
		var x := eje + lado * (r + 0.14)
		C.saliente(f, x - 0.2, x + 0.2, arranque - 0.18, arranque + 0.06, 0.0, 0.12)
	if p["tipo"] == &"arco" and paso == 0.0:
		_relleno(f, e, eje, r, y0, arranque, hondo, p, semilla)


## Hoja del vano de medio punto: vidrio con carpintería, y portón o barandal al pie.
static func _relleno(f: F, e: Dictionary, eje: float, r: float, y0: float, arranque: float, hondo: float, p: Dictionary, semilla: int) -> void:
	var tope := arranque + r
	Vanos.vidrio(f, e, semilla * 37 & 255, (semilla * 7919) % 100 < 28, eje - r, eje + r, y0, tope, -hondo + 0.02)
	C.pinta(f, e["marco"])
	f.ambient(0.7, 0.8)
	for x: float in [eje - r + 0.06, eje, eje + r - 0.06]:
		C.pano(f, x - 0.06, x + 0.06, y0, tope, -hondo + 0.05)
	C.pano(f, eje - r, eje + r, arranque - 0.07, arranque + 0.07, -hondo + 0.06)
	if y0 < 1.0:
		C.pinta(f, e["puerta"])
		C.pano(f, eje - r, eje + r, y0, y0 + (2.6 if semilla % 4 == 0 else 0.9), -hondo + 0.08)
	elif p.get("balcon", true) and semilla % 2 == 0:
		_barandal(f, e, eje - r - 0.25, eje + r + 0.25, y0, 0.55)


## Losa volada con ménsulas y barandal de hierro en paños delgados.
static func _barandal(f: F, e: Dictionary, x0: float, x1: float, y: float, vuelo: float) -> void:
	C.pinta(f, e["adorno"])
	f.ambient(0.6, 1.0)
	C.saliente(f, x0, x1, y - 0.02, y + 0.16, 0.0, vuelo)
	for x: float in [x0 + 0.25, x1 - 0.25]:
		C.saliente(f, x - 0.1, x + 0.1, y - 0.42, y - 0.02, 0.0, vuelo * 0.6, "blr")
	Kit.iron(f)
	C.saliente(f, x0, x1, y + 1.0, y + 1.06, vuelo - 0.05, vuelo, "t")
	var n := ceili((x1 - x0) / 0.34)
	for i in n + 1:
		var x := lerpf(x0, x1 - 0.03, float(i) / n)
		C.pano(f, x, x + 0.03, y + 0.16, y + 1.0, vuelo - 0.02)


static func _balcon(f: F, e: Dictionary, x0: float, x1: float, y0: float, p: Dictionary, noble: bool, semilla: int) -> void:
	var eje := (x0 + x1) * 0.5
	var a := eje - float(p["vano"]) * 0.5
	var b := eje + float(p["vano"]) * 0.5
	var bajo: float = y0 + p["antepecho"]
	var alto: float = y0 + p["dintel"]
	C.pinta(f, e["muro"])
	f.ambient(0.85, 1.0)
	C.pano(f, x0, a, y0, y0 + p["alto"], 0.0)
	C.pano(f, b, x1, y0, y0 + p["alto"], 0.0)
	C.pano(f, a, b, y0, bajo, 0.0)
	C.pano(f, a, b, alto, y0 + p["alto"], 0.0)
	f.ambient(0.5, 0.6)
	C.canto_der(f, a, bajo, alto, -0.3, 0.0)
	C.canto_izq(f, b, bajo, alto, -0.3, 0.0)
	C.debajo(f, a, b, alto, -0.3, 0.0)
	C.encima(f, a, b, bajo, -0.3, 0.0)
	Vanos.vidrio(f, e, semilla * 53 & 255, (semilla * 7331) % 100 < 26, a, b, bajo, alto, -0.28)
	C.pinta(f, e["marco"])
	C.pano(f, eje - 0.05, eje + 0.05, bajo, alto, -0.25)
	C.pano(f, a, b, lerpf(bajo, alto, 0.72), lerpf(bajo, alto, 0.72) + 0.09, -0.24)
	C.pinta(f, e["adorno"])
	f.ambient(0.8, 1.0)
	C.saliente(f, a - 0.3, b + 0.3, alto + 0.12, alto + 0.34, 0.0, 0.26, "tblr" if noble else "b")
	if not noble:
		return
	C.saliente(f, a - 0.26, a, bajo, alto + 0.12, 0.0, 0.09, "lr")
	C.saliente(f, b, b + 0.26, bajo, alto + 0.12, 0.0, 0.09, "lr")
	f.tri(Vector3(a - 0.3, alto + 0.34, 0.18), Vector3(b + 0.3, alto + 0.34, 0.18), Vector3(eje, alto + 0.86, 0.18))
	if p["antepecho"] < 0.3:
		_barandal(f, e, a - 0.35, b + 0.35, y0, 0.6)


## Fondo, techo y puertas de la galería que corre detrás de los arcos.
static func _galeria(f: F, e: Dictionary, w: float, y0: float, p: Dictionary, n: int, paso: float) -> void:
	var z: float = -p.get("hondo", 3.6)
	var cr := w / n
	C.pinta(f, e["muro"])
	f.ambient(0.45, 0.6)
	var medio := cr * 0.5 if paso != 0.0 else 0.0
	if medio > 0.0:
		C.pano(f, 0.0, w * 0.5 - medio, y0, y0 + p["alto"], z)
		C.pano(f, w * 0.5 + medio, w, y0, y0 + p["alto"], z)
	else:
		C.pano(f, 0.0, w, y0, y0 + p["alto"], z)
	C.debajo(f, 0.0, w, y0 + p["alto"] - 0.12, z, 0.0)
	if y0 > 0.5:
		f.ambient(0.6, 0.6)
		C.encima(f, 0.0, w, y0 + 0.02, z, 0.0)
	for i in n:
		if medio > 0.0 and i == n / 2:
			continue
		var x := (i + 0.5) * cr
		C.pinta(f, e["puerta"])
		f.ambient(0.6, 0.6)
		C.pano(f, x - 0.7, x + 0.7, y0, y0 + 2.9, z + 0.04)
		if y0 > 0.5:
			Kit.iron(f)
			C.saliente(f, x - float(p["r"]), x + float(p["r"]), y0 + 0.98, y0 + 1.05, -0.4, -0.34, "t")
			C.pano(f, x - float(p["r"]), x + float(p["r"]), y0 + 0.5, y0 + 0.54, -0.36)


## Entablamento y pretil con almohadillas: la silueta contra el cielo.
static func _corona(f: F, w: float, y: float, e: Dictionary, esquina: float) -> void:
	C.pinta(f, e["adorno"])
	f.ambient(0.7, 1.0)
	C.moldura(f, w, y - 0.8, Kit.entablature(0.0, 1.0, 0.16, 0.62), esquina, esquina)
	C.pinta(f, e["base"])
	C.pano(f, 0.0, w, y + 0.2, y + PRETIL, 0.0)
	C.pinta(f, e["adorno"])
	C.saliente(f, -0.1, w + 0.1, y + PRETIL, y + PRETIL + 0.16, -0.35, 0.1, "tb")
	if esquina > 0.0:
		var n := maxi(1, roundi(w / 9.0))
		for i in n + 1:
			var x := lerpf(0.4, w - 0.4, float(i) / n)
			C.saliente(f, x - 0.4, x + 0.4, y + 0.2, y + PRETIL + 0.4, -0.4, 0.08)


static func _azotea(f: F, talla: Vector2, patio: Vector2, y: float, e: Dictionary, lod: int) -> void:
	f.paint(F.Layer.CONCRETE, LOSA)
	f.ambient(0.9, 0.9)
	var a := talla * 0.5
	var b := patio * 0.5
	C.encima(f, -a.x, a.x, y, b.y, a.y)
	C.encima(f, -a.x, a.x, y, -a.y, -b.y)
	if b.x > 0.0:
		C.encima(f, -a.x, -b.x, y, -b.y, b.y)
		C.encima(f, b.x, a.x, y, -b.y, b.y)
	if lod > 0:
		return
	C.pinta(f, e["base"])
	for lado in 4:
		var w := talla.x if lado % 2 == 0 else talla.y
		var otro := talla.y if lado % 2 == 0 else talla.x
		var previo := f.xf
		f.xf = previo * Transform3D(Basis(Vector3.UP, lado * PI * 0.5), Vector3.ZERO)
		C.pano(f, -w * 0.5, w * 0.5, y, y + PRETIL + 0.1, -otro * 0.5 + 0.3)
		f.xf = previo


static func _lejos(f: F, w: float, alto: float, e: Dictionary, lod: int) -> void:
	if lod >= 2:
		C.pinta(f, e["muro"])
		f.ambient(0.7, 1.0)
		C.pano(f, 0.0, w, 0.0, alto + PRETIL, 0.0)
		return
	Lejano.vanos(f, e["muro"], w, alto - 0.8)
	C.pinta(f, e["adorno"])
	f.ambient(0.8, 1.0)
	f.quad(Vector3(0, alto - 0.8, 0.02), Vector3(w, alto - 0.8, 0.02), Vector3(w + 0.5, alto + 0.2, 0.55), Vector3(-0.5, alto + 0.2, 0.55))
	C.pano(f, 0.0, w, alto + 0.2, alto + PRETIL + 0.2, 0.0)


## Cajas de colisión del edificio, con el zaguán libre. `c` es el centro en planta.
static func cajas(out: PackedFloat32Array, c: Vector2, d: Dictionary) -> void:
	var a := Vector2(d["ancho"], d["fondo"])
	var b: Vector2 = d.get("patio", Vector2.ZERO)
	var h := altura(d)
	if b.x <= 0.0:
		caja(out, Vector3(c.x, h * 0.5, c.y), Vector3(a.x, h, a.y))
		return
	var ala := (a - b) * 0.5
	caja(out, Vector3(c.x, h * 0.5, c.y - (b.y + ala.y) * 0.5), Vector3(a.x, h, ala.y))
	for s: float in [-1.0, 1.0]:
		caja(out, Vector3(c.x + s * (b.x + ala.x) * 0.5, h * 0.5, c.y), Vector3(ala.x, h, b.y))
	var r: float = d["pisos"][0].get("r", 1.5) if d.get("paso", false) else 0.0
	for s: float in [-1.0, 1.0]:
		var w := a.x * 0.5 - r
		caja(out, Vector3(c.x + s * (r + w * 0.5), h * 0.5, c.y + (b.y + ala.y) * 0.5), Vector3(w, h, ala.y))


static func caja(out: PackedFloat32Array, centro: Vector3, talla: Vector3, giro := 0.0) -> void:
	out.append_array(PackedFloat32Array([centro.x, centro.y, centro.z, talla.x, talla.y, talla.z, giro]))
