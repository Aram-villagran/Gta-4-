extends RefCounted
## Iglesia del Sagrado Corazón en Segundo Barrio: ladrillo rojo neorrománico con torre
## lateral, rosetón y portada de arcos, su escuela, el patio y un mural. Lote de 83 por 129 m.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Mural := preload("res://scripts/corridor/lots/mural.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

## Frente poniente-oriente: la iglesia mira al sur (+Z).
const NAVE := [-30.0, -10.0, 4.0, 52.0]
const TORRE := [-10.0, -3.0, 45.0, 52.0]
const ESCUELA := [8.0, 38.0, 22.0, 60.0]
const CASA := [-34.0, -8.0, -58.0, -34.0]
const ALERO := 11.0
const CUMBRE := 18.0
const ROJO := [F.Layer.BRICK_RED, Color(1.0, 0.84, 0.78)]


static func _estilo() -> Dictionary:
	return Fachada.estilo(ROJO, Kit.PIEDRA, Color(0.86, 0.82, 0.72), Color(0.3, 0.14, 0.09), {"base": Kit.PIEDRA, "luz": 0.25})


static func build(f: F, lod: int) -> void:
	var e := _estilo()
	_nave(f, e, lod)
	_torre(f, e, lod)
	Kit.cuerpo(f, lod, {"caja": ESCUELA, "e": e, "pb": 4.2, "pisos": 2, "alto": 3.8, "crujia": 4.2, "vano": 2.4, "dintel": 3.0,
		"hoja": "pareada", "perfil": Remates.TEXANA, "tienda": false})
	Kit.cuerpo(f, lod, {"caja": CASA, "e": e, "pb": 3.8, "pisos": 1, "alto": 3.4, "crujia": 3.6, "vano": 1.3, "perfil": Remates.SENCILLA, "tienda": false})
	if lod > 0:
		return
	_portada(f, e)
	_patio(f)
	Kit.equipos(f, ESCUELA, 11.9, ROJO)


static func build_boxes() -> PackedFloat32Array:
	var out := Kit.caja(NAVE, 14.0)
	out.append_array(Kit.caja(TORRE, 30.0))
	out.append_array(Kit.caja(ESCUELA, 12.5))
	out.append_array(Kit.caja(CASA, 8.0))
	out.append_array(Kit.caja([8.0, 38.0, -58.0, -57.6], 4.0))
	return out


static func anchors() -> Dictionary:
	return {&"arbol": PackedFloat32Array([0.0, 20.0, 0.4, 0.0, 0.0, 2.0, 12.0, 5.0, 1.0, 30.0, -8.0, 3.0, 20.0, -30.0, 2.2, -36.0, -10.0, 0.0]),
		&"banca": PackedFloat32Array([3.0, 34.0, PI * 0.5, 3.0, 24.0, PI * 0.5, 14.0, -10.0, 0.0])}


static func _nave(f: F, e: Dictionary, lod: int) -> void:
	var home := f.xf
	var ancho: float = NAVE[1] - NAVE[0]
	var fondo: float = NAVE[3] - NAVE[2]
	var base := home * Transform3D(Basis.IDENTITY, Vector3(NAVE[0], 0.0, NAVE[3]))
	var rng := RandomNumberGenerator.new()
	for lado in 4:
		f.xf = C.cara(base, ancho, fondo, lado)
		var largo := ancho if lado % 2 == 0 else fondo
		C.pinta(f, ROJO)
		f.ambient(0.6, 1.0)
		if lado % 2 == 0:
			C.pano(f, 0.0, largo, 0.0, ALERO, 0.0)
			f.tri(Vector3(0.0, ALERO, 0.0), Vector3(largo, ALERO, 0.0), Vector3(largo * 0.5, CUMBRE, 0.0))
		elif lod > 0:
			C.pano(f, 0.0, largo, 0.0, ALERO, 0.0)
		else:
			_costado(f, e, rng, largo)
	f.xf = base
	_tejado(f, ancho, fondo)
	f.xf = home


## Costado de contrafuertes con vitrales de medio punto entre ellos.
static func _costado(f: F, e: Dictionary, rng: RandomNumberGenerator, largo: float) -> void:
	C.pano(f, 0.0, largo, 0.0, ALERO, 0.0)
	var n := 8
	for i in n + 1:
		var x := clampf(largo * i / n, 0.5, largo - 0.5)
		C.pinta(f, ROJO)
		C.saliente(f, x - 0.45, x + 0.45, 0.0, 8.6, 0.0, 0.9, "tlr")
		if i == n:
			break
		var c := largo * (i + 0.5) / n
		C.pinta(f, Kit.PIEDRA)
		C.saliente(f, c - 1.05, c + 1.05, 3.0, 3.25, 0.0, 0.2)
		_vitral(f, Vector3(c, 3.25, 0.03), 0.8, 4.0, rng.randi() % 256)
	C.pinta(f, Kit.PIEDRA)
	C.saliente(f, 0.0, largo, ALERO - 0.5, ALERO, 0.0, 0.3)


static func _vitral(f: F, p: Vector3, medio: float, alto: float, semilla: int) -> void:
	var tonos: Array[Color] = [Color(0.2, 0.3, 0.6), Color(0.6, 0.2, 0.2), Color(0.7, 0.55, 0.2), Color(0.2, 0.5, 0.4)]
	C.pinta(f, Kit.PIEDRA)
	for i in 4:
		f.paint(F.Layer.SMOOTH, tonos[(i + semilla) % 4], F.Mode.GLASS, semilla, 200)
		C.pano(f, p.x - medio, p.x + medio, p.y + alto * i * 0.25, p.y + alto * (i + 1) * 0.25, p.z)
	var centro := p + Vector3(0.0, alto, 0.0)
	for i in 6:
		var a := i * PI / 6.0
		var b := (i + 1) * PI / 6.0
		f.paint(F.Layer.SMOOTH, tonos[i % 4], F.Mode.GLASS, semilla, 200)
		f.tri(centro, centro + Vector3(cos(a), sin(a), 0.0) * medio, centro + Vector3(cos(b), sin(b), 0.0) * medio)
		C.pinta(f, Kit.PIEDRA)
		f.beam(centro + Vector3(cos(a), sin(a), 0.0) * (medio + 0.12), centro + Vector3(cos(b), sin(b), 0.0) * (medio + 0.12), 0.26, 0.2, Vector3.BACK)
	for lado: float in [-1.0, 1.0]:
		C.saliente(f, p.x + lado * (medio + 0.12) - 0.12, p.x + lado * (medio + 0.12) + 0.12, p.y, p.y + alto, p.z - 0.03, p.z + 0.1, "lr")


static func _tejado(f: F, ancho: float, fondo: float) -> void:
	var medio := ancho * 0.5
	f.paint(F.Layer.ROOF_TILE, Color(0.62, 0.42, 0.36))
	f.ambient(0.95, 1.0)
	f.quad(Vector3(-0.6, ALERO - 0.4, -fondo - 0.5), Vector3(-0.6, ALERO - 0.4, 0.3), Vector3(medio, CUMBRE + 0.1, 0.3), Vector3(medio, CUMBRE + 0.1, -fondo - 0.5))
	f.quad(Vector3(ancho + 0.6, ALERO - 0.4, 0.3), Vector3(ancho + 0.6, ALERO - 0.4, -fondo - 0.5), Vector3(medio, CUMBRE + 0.1, -fondo - 0.5), Vector3(medio, CUMBRE + 0.1, 0.3))


static func _torre(f: F, e: Dictionary, lod: int) -> void:
	var c := Vector3((TORRE[0] + TORRE[1]) * 0.5, 0.0, (TORRE[2] + TORRE[3]) * 0.5)
	C.pinta(f, ROJO)
	f.ambient(0.6, 1.0)
	f.box(c + Vector3(0.0, 10.0, 0.0), Vector3(7.0, 20.0, 7.0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			f.box(c + Vector3(x * 2.8, 22.4, z * 2.8), Vector3(1.4, 4.8, 1.4), "bt")
	C.pinta(f, Kit.PIEDRA)
	for y: float in [9.0, 19.9, 24.9]:
		f.box(c + Vector3(0.0, y, 0.0), Vector3(7.7, 0.5, 7.7), "")
	f.paint(F.Layer.ROOF_TILE, Color(0.45, 0.34, 0.32))
	f.lathe(c + Vector3(0.0, 25.1, 0.0), PackedVector2Array([Vector2(5.3, 0.0), Vector2(0.0, 7.6)]), 4, TAU, PI * 0.25)
	f.paint(F.Layer.SMOOTH, Color(0.85, 0.8, 0.66), F.Mode.METAL, 140, 90)
	f.box(c + Vector3(0.0, 33.6, 0.0), Vector3(0.14, 2.2, 0.14))
	f.box(c + Vector3(0.0, 33.9, 0.0), Vector3(1.1, 0.14, 0.14))
	if lod > 0:
		return
	f.lathe(c + Vector3(0.0, 21.0, 0.0), PackedVector2Array([Vector2(1.1, 0.0), Vector2(0.8, 0.5), Vector2(0.5, 1.5), Vector2(0.0, 1.7)]), 10)
	var home := f.xf
	for lado in 4:
		f.xf = C.cara(home * Transform3D(Basis.IDENTITY, Vector3(TORRE[0], 0.0, TORRE[3])), 7.0, 7.0, lado)
		for x: float in [0.0, 6.1]:
			C.pinta(f, ROJO)
			C.saliente(f, x, x + 0.9, 0.0, 19.6, 0.0, 0.25, "lr")
		for y: float in [3.4, 10.6]:
			_vitral(f, Vector3(3.5, y, 0.03), 0.6, 3.0, lado * 40)
		Vanos.arco(f, e, 1.4, 5.6, 22.4, 24.7, 1.8, 0.8, 8)
	f.xf = home


## Portada: gradas, tres arcos de piedra con puertas, rosetón, nicho y cruz del piñón.
static func _portada(f: F, e: Dictionary) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis.IDENTITY, Vector3(NAVE[0], 0.0, NAVE[3]))
	C.pinta(f, Kit.PIEDRA)
	f.ambient(0.7, 1.0)
	for k in 3:
		C.saliente(f, 3.0 + k * 0.4, 17.0 - k * 0.4, 0.15 + k * 0.14, 0.29 + k * 0.14, 0.0, 3.4 - k * 0.6)
	for i in 3:
		var x := 4.6 + i * 3.7
		var ancho := 3.4
		f.xf = home * Transform3D(Basis.IDENTITY, Vector3(NAVE[0] + x, 0.57, NAVE[3] + 0.9))
		C.pinta(f, Kit.PIEDRA)
		C.saliente(f, 0.0, 0.7, 0.0, 3.0, -0.9, 0.0, "lr")
		C.saliente(f, ancho - 0.7, ancho, 0.0, 3.0, -0.9, 0.0, "lr")
		Vanos.arco(f, e, 0.0, ancho, 3.0, 5.2, 1.0, 0.9, 8)
		C.pinta(f, Kit.PIEDRA)
		C.saliente(f, -0.15, ancho + 0.15, 5.2, 5.6, -0.9, 0.2)
		f.paint(F.Layer.SMOOTH, Color(0.34, 0.17, 0.1))
		C.pano(f, 0.7, ancho - 0.7, 0.0, 4.0, -0.86)
		f.paint(F.Layer.SMOOTH, Color(0.16, 0.08, 0.05))
		for k: float in [0.9, 1.78]:
			C.saliente(f, k, k + 0.72, 0.3, 2.6, -0.86, -0.8)
	f.xf = home * Transform3D(Basis.IDENTITY, Vector3(NAVE[0] + 10.0, 10.6, NAVE[3]))
	_roseton(f)
	f.xf = home
	Kit.texto(f, Vector3(-20.0, 6.75, 52.05), 0.0, "SAGRADO CORAZON", 0.62, Color(0.9, 0.84, 0.7))


static func _roseton(f: F) -> void:
	for i in 16:
		var a := i * TAU / 16.0
		var b := (i + 1) * TAU / 16.0
		var pa := Vector3(cos(a), sin(a), 0.0)
		var pb := Vector3(cos(b), sin(b), 0.0)
		f.paint(F.Layer.SMOOTH, [Color(0.7, 0.2, 0.18), Color(0.2, 0.3, 0.62), Color(0.8, 0.6, 0.2)][i % 3], F.Mode.GLASS, 30, 220)
		f.tri(Vector3(0, 0, 0.04), pa * 2.1 + Vector3(0, 0, 0.04), pb * 2.1 + Vector3(0, 0, 0.04))
		C.pinta(f, Kit.PIEDRA)
		f.beam(pa * 2.3 + Vector3(0, 0, 0.05), pb * 2.3 + Vector3(0, 0, 0.05), 0.5, 0.4, Vector3.BACK)
		if i % 2 == 0:
			f.beam(pa * 0.4 + Vector3(0, 0, 0.08), pa * 2.1 + Vector3(0, 0, 0.08), 0.12, 0.12, Vector3.BACK)
	f.box(Vector3(0.0, 9.0, 0.0), Vector3(0.24, 2.8, 0.24))
	f.box(Vector3(0.0, 9.5, 0.0), Vector3(1.5, 0.24, 0.24))


## Patio escolar: cancha de baloncesto, barda con mural y jardín de la parroquia.
static func _patio(f: F) -> void:
	Kit.suelo(f, [-8.0, 6.0, 4.0, 44.0], 0.17, F.Layer.ASHLAR, Color(0.8, 0.68, 0.56))
	Kit.suelo(f, [9.0, 37.0, -52.0, -2.0], 0.17, F.Layer.ASPHALT, Color(0.75, 0.82, 0.78))
	f.paint(F.Layer.SMOOTH, Color(0.9, 0.88, 0.8), F.Mode.PAINT)
	for z: float in [-51.0, -27.0, -3.0]:
		C.encima(f, 10.0, 36.0, 0.185, z - 0.05, z + 0.05)
	for x: float in [10.0, 36.0]:
		C.encima(f, x - 0.05, x + 0.05, 0.185, -51.0, -3.0)
	for z: float in [-49.0, -5.0]:
		var s := signf(z + 27.0)
		f.paint(F.Layer.SMOOTH, Color(0.3, 0.32, 0.34), F.Mode.METAL, 140, 130)
		C.barra(f, Vector3(23.0, 0.15, z + s), Vector3(23.0, 3.9, z), 0.16)
		f.paint(F.Layer.SMOOTH, Color(0.92, 0.92, 0.9))
		f.box(Vector3(23.0, 3.6, z - s * 0.3), Vector3(1.8, 1.1, 0.06), "")
	C.pinta(f, [F.Layer.STUCCO, Color(0.9, 0.82, 0.66)])
	f.box(Vector3(23.0, 2.1, -57.8), Vector3(30.0, 4.0, 0.4), "b")
	Mural.pinta(f, 8.4, 37.6, 0.4, 3.9, -57.58, 0)
