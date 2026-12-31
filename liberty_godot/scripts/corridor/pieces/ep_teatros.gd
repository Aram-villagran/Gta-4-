extends RefCounted
## Manzana del Plaza Theatre (norte, colonial español con torre y marquesina a El Paso
## Street) y del Hotel Paso del Norte (sur, diez pisos de ladrillo con la cúpula del
## lobby), separados por un callejón. Lote de 79 por 133 m: el frente mira a +X.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const FRENTE := [21.0, 39.5, -66.5, -22.5]
const SALA := [-38.0, 21.0, -64.0, -25.0]
const TORRE := Vector3(35.0, 0.0, -62.0)
const BASE_HOTEL := [-12.0, 39.5, 6.0, 66.5]
const ALAS := [[-12.0, 39.5, 6.0, 23.0], [-12.0, 39.5, 49.5, 66.5], [-12.0, 4.0, 23.0, 49.5]]
const ANEXO := [-39.5, -17.0, 20.0, 66.5]
const CREMA := [F.Layer.STUCCO, Color(0.95, 0.87, 0.72)]
const TEJA := [F.Layer.ROOF_TILE, Color(0.9, 0.55, 0.4)]
const VITRALES: Array[Color] = [Color(0.16, 0.42, 0.62), Color(0.86, 0.66, 0.2), Color(0.2, 0.52, 0.4), Color(0.9, 0.86, 0.7)]


static func build(f: F, lod: int) -> void:
	var e := Fachada.estilo(CREMA, Kit.PIEDRA, Kit.BRONCE, Color(0.35, 0.16, 0.08), {"base": Kit.PIEDRA, "luz": 0.3})
	Kit.cuerpo(f, lod, {"caja": FRENTE, "e": e, "pb": 5.4, "pisos": 2, "alto": 3.8, "crujia": 5.4, "vano": 1.9,
		"dintel": 2.9, "pretil": 1.6, "hoja": "pareada", "ciegas": [C.ATRAS]})
	var liso := Fachada.estilo(Kit.CAFE, CREMA, Kit.BRONCE, Kit.BRONCE)
	Kit.cuerpo(f, lod, {"caja": SALA, "e": liso, "pisos": 0, "pretil": 19.0, "ciegas": [0, 1, 2, 3], "perfil": Remates.SENCILLA})
	_torre(f, lod)
	_hotel(f, lod)
	if lod == 0:
		_marquesina(f)
		_copete(f)
		_domo(f)
		_callejon(f)


static func build_boxes() -> PackedFloat32Array:
	var out := Kit.caja(FRENTE, 14.6)
	out.append_array(Kit.caja(SALA, 19.0))
	out.append_array(Kit.caja([32.0, 38.0, -65.0, -59.0], 27.0))
	out.append_array(Kit.caja(BASE_HOTEL, 9.9))
	for q: Array in ALAS:
		out.append_array(Kit.caja(q, 37.0))
	out.append_array(Kit.caja(ANEXO, 20.5))
	return out


## Torre con campanario abierto, remate mixtilíneo y cupulín de azulejo.
static func _torre(f: F, lod: int) -> void:
	var e := Fachada.estilo(CREMA, Kit.PIEDRA, Kit.BRONCE, Kit.BRONCE)
	Kit.cuerpo(f, lod, {"caja": [32.0, 38.0, -65.0, -59.0], "e": e, "pisos": 0, "pretil": 21.0, "ciegas": [0, 1, 2, 3]})
	C.pinta(f, CREMA)
	f.ambient(0.7, 1.0)
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		f.box(TORRE + Vector3(c.x * 2.1, 23.2, c.y * 2.1), Vector3(1.2, 4.4, 1.2))
	C.pinta(f, Kit.PIEDRA)
	f.box(TORRE + Vector3(0.0, 25.7, 0.0), Vector3(6.4, 0.7, 6.4), "")
	f.paint(F.Layer.ROOF_TILE, Color(0.3, 0.55, 0.62))
	f.lathe(TORRE, PackedVector2Array([Vector2(2.7, 26.0), Vector2(2.5, 27.6), Vector2(1.5, 29.0), Vector2(0.35, 29.7), Vector2(0.3, 31.4), Vector2(0.0, 31.6)]), 12 if lod == 0 else 6)
	if lod > 0:
		return
	f.paint(F.Layer.SMOOTH, Color(0.62, 0.45, 0.16), F.Mode.METAL, 200, 90)
	f.lathe(TORRE + Vector3(0.0, 22.4, 0.0), PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.75, 0.5), Vector2(0.6, 1.3), Vector2(0.0, 1.6)]), 10)
	for y: float in [15.0, 18.0]:
		for lado in 4:
			var giro := lado * PI * 0.5
			var p := TORRE + Vector3(sin(giro), 0.0, cos(giro)) * 3.02 + Vector3(0.0, y, 0.0)
			f.paint(F.Layer.SMOOTH, Color(0.1, 0.1, 0.1))
			f.box(p, Vector3(1.0, 1.9, 0.06) if lado % 2 == 0 else Vector3(0.06, 1.9, 1.0))


## Remate mixtilíneo sobre la entrada, con óculo y pináculos.
static func _copete(f: F) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(39.55, 0.0, -42.0))
	for paso: Array in [[7.0, 14.4, 1.6], [5.0, 16.0, 1.5], [3.0, 17.5, 1.3], [1.4, 18.8, 0.9]]:
		C.pinta(f, CREMA)
		f.ambient(0.9, 1.0)
		f.box(Vector3(0.0, paso[1] + paso[2] * 0.5, -0.4), Vector3(paso[0] * 2.0, paso[2], 0.8))
		C.pinta(f, Kit.PIEDRA)
		f.box(Vector3(0.0, paso[1] + paso[2], -0.4), Vector3(paso[0] * 2.0 + 0.3, 0.22, 1.0), "")
		for lado: float in [-1.0, 1.0]:
			f.lathe(Vector3(lado * paso[0], paso[1] + paso[2], -0.4), PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.16, 0.4), Vector2(0.28, 0.75), Vector2(0.0, 1.5)]), 6)
	f.paint(F.Layer.SMOOTH, Color(0.12, 0.1, 0.09))
	f.xf = f.xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 16.6, 0.0))
	f.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.95, 0.02), Vector2(0.0, 0.06)]), 14)
	f.xf = home


## Marquesina de tres caras con focos, cartelera y anuncio vertical de neón.
static func _marquesina(f: F) -> void:
	var x := 39.5
	f.paint(F.Layer.SMOOTH, Color(0.52, 0.09, 0.08))
	f.ambient(0.9, 1.0)
	f.box(Vector3(x + 1.5, 5.0, -42.0), Vector3(3.0, 1.5, 13.0), "")
	f.paint(F.Layer.SMOOTH, Color(1.0, 0.86, 0.55), F.Mode.LAMP, 0, 150)
	f.box(Vector3(x + 1.5, 4.24, -42.0), Vector3(2.7, 0.06, 12.6), "t")
	f.paint(F.Layer.SMOOTH, Color(0.96, 0.93, 0.84), F.Mode.LAMP, 0, 60)
	f.box(Vector3(x + 3.02, 4.95, -42.0), Vector3(0.05, 1.0, 11.6), "")
	Kit.texto(f, Vector3(x + 3.08, 5.02, -42.0), PI * 0.5, "HOY  CONCIERTO DE GALA", 0.36, Color(0.1, 0.08, 0.08))
	Kit.texto(f, Vector3(x + 3.08, 4.56, -42.0), PI * 0.5, "TONIGHT 8 PM", 0.32, Color(0.5, 0.06, 0.05))
	for i in 27:
		f.paint(F.Layer.SMOOTH, Color(1.0, 0.8, 0.4), F.Mode.LAMP, 0, 220)
		f.box(Vector3(x + 3.04, 5.68, -48.3 + i * 0.484), Vector3(0.12, 0.12, 0.12), "w")
	f.paint(F.Layer.SMOOTH, Color(0.13, 0.2, 0.32))
	f.box(Vector3(x + 1.1, 11.2, -51.5), Vector3(1.9, 9.6, 0.5), "")
	for k in 5:
		for lado: float in [0.0, PI]:
			Kit.texto(f, Vector3(x + 1.1, 14.2 - k * 1.8, -51.5 + (0.29 if lado == 0.0 else -0.29)), lado, "PLAZA"[k], 1.3, Color(1.0, 0.72, 0.25), true)
	# Taquilla exenta y puertas de madera bajo la marquesina.
	C.pinta(f, Kit.PIEDRA)
	f.box(Vector3(x + 0.6, 1.3, -42.0), Vector3(1.6, 2.6, 2.2))


static func _hotel(f: F, lod: int) -> void:
	var e := Fachada.estilo(Kit.LADRILLO, Kit.PIEDRA, Color(0.9, 0.87, 0.8), Kit.BRONCE, {"base": Kit.PIEDRA, "luz": 0.34})
	var bajo := e.duplicate()
	bajo["muro"] = Kit.PIEDRA
	Kit.cuerpo(f, lod, {"caja": BASE_HOTEL, "e": bajo, "pb": 5.0, "pisos": 1, "alto": 3.85, "crujia": 5.2, "vano": 2.6,
		"dintel": 2.9, "pretil": 1.0, "hoja": "pareada"})
	for i in ALAS.size():
		Kit.cuerpo(f, lod, {"caja": ALAS[i], "e": e, "y0": 8.85, "pisos": 8, "crujia": 3.5, "vano": 1.45, "pretil": 3.2,
			"reticula": true, "ocultas": [C.FRENTE, C.ATRAS] if i == 2 else []})
	var anexo := Fachada.estilo(Kit.CAFE, Kit.PIEDRA, Kit.VERDE, Kit.VERDE)
	Kit.cuerpo(f, lod, {"caja": ANEXO, "e": anexo, "pb": 4.6, "pisos": 4, "alto": 3.7, "crujia": 4.2, "vano": 1.8, "dintel": 2.8})
	if lod > 0:
		return
	for i in 2:
		Kit.equipos(f, ALAS[i], 35.2, Kit.CAFE)
	Kit.tanque(f, Vector3(-5.0, 35.2, 36.0))
	f.paint(F.Layer.SMOOTH, Color(0.16, 0.13, 0.12), F.Mode.METAL, 120, 140)
	for y: float in [38.6, 42.2]:
		f.box(Vector3(30.0, y, 58.0), Vector3(0.2, 0.2, 15.0), "")
	Kit.texto(f, Vector3(30.2, 38.9, 58.0), PI * 0.5, "HOTEL", 3.0, Color(1.0, 0.35, 0.2), true)
	Kit.texto(f, Vector3(39.7, 8.0, 36.3), PI * 0.5, "PASO DEL NORTE", 1.0, Kit.BRONCE)
	Remates.marquesina(_al_este(f, Vector3(39.5, 0.0, 44.0)), [F.Layer.SMOOTH, Kit.BRONCE], 0.0, 15.0, 4.1, 2.8, Color(1.0, 0.7, 0.3))
	_deshaz(f, Vector3(39.5, 0.0, 44.0))


static func _al_este(f: F, p: Vector3) -> F:
	f.xf = f.xf * Transform3D(Basis(Vector3.UP, PI * 0.5), p)
	return f


static func _deshaz(f: F, p: Vector3) -> void:
	f.xf = f.xf * Transform3D(Basis(Vector3.UP, PI * 0.5), p).affine_inverse()


## Cúpula de vitral del lobby sobre el patio, visible desde la calle entre las dos alas.
static func _domo(f: F) -> void:
	var p := Vector3(21.0, 9.0, 36.3)
	C.pinta(f, Kit.PIEDRA)
	f.lathe(p, PackedVector2Array([Vector2(8.4, 0.0), Vector2(8.4, 1.6), Vector2(8.8, 1.7), Vector2(8.8, 2.1), Vector2(7.9, 2.1)]), 24)
	for i in 24:
		f.paint(F.Layer.SMOOTH, VITRALES[i % 4], F.Mode.LAMP, 0, 46)
		f.lathe(p, PackedVector2Array([Vector2(7.9, 2.1), Vector2(7.2, 4.6), Vector2(5.2, 6.8), Vector2(2.6, 8.1), Vector2(1.0, 8.5)]), 1, TAU / 24.0, i * TAU / 24.0)
	f.paint(F.Layer.SMOOTH, Color(0.3, 0.45, 0.36), F.Mode.METAL, 120, 130)
	f.lathe(p, PackedVector2Array([Vector2(1.1, 8.4), Vector2(1.1, 9.4), Vector2(0.3, 10.0), Vector2(0.0, 11.4)]), 10)


## Callejón de servicio entre el teatro y el hotel: escaleras, contenedores y cables.
static func _callejon(f: F) -> void:
	Kit.suelo(f, [-39.5, 39.5, -22.5, 6.0], 0.17, F.Layer.ASPHALT, Color(0.72, 0.7, 0.68))
	Kit.suelo(f, [-39.5, 39.5, -9.0, -7.6], 0.18, F.Layer.CONCRETE, Color(0.62, 0.6, 0.57))
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, PI), Vector3(26.0, 9.0, 6.0))
	Remates.escalera_incendios(f, 0.0, 0.1, 8, 3.0)
	f.xf = home
	for i in 4:
		f.paint(F.Layer.CORRUGATED, [Color(0.2, 0.36, 0.26), Color(0.24, 0.3, 0.42)][i % 2])
		f.ambient(0.5, 1.0)
		f.box(Vector3(-30.0 + i * 13.0, 0.85, 4.6), Vector3(2.0, 1.4, 1.3))
	f.paint(F.Layer.SMOOTH, Color(0.9, 0.85, 0.7), F.Mode.PAINT)
	for i in 9:
		f.box(Vector3(-34.0 + i * 2.8, 0.19, -18.5), Vector3(0.12, 0.01, 5.2), "b")
