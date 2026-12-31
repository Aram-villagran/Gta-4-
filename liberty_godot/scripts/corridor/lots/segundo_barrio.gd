extends RefCounted
## Segundo Barrio: vecindades de ladrillo con galería de madera a la calle, casitas de
## porche, muros ciegos con mural y tienda de dos pisos en las esquinas.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const ElPaso := preload("res://scripts/corridor/lots/el_paso.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Mural := preload("res://scripts/corridor/lots/mural.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const GALERIA := 2.4
const JARDIN := 4.0
const COLORES: Array[Color] = [Color(0.86, 0.6, 0.42), Color(0.55, 0.72, 0.7), Color(0.9, 0.78, 0.5), Color(0.8, 0.5, 0.46), Color(0.9, 0.87, 0.78)]
const MADERAS: Array[Color] = [Color(0.2, 0.36, 0.33), Color(0.86, 0.82, 0.72), Color(0.42, 0.2, 0.15), Color(0.24, 0.32, 0.44)]


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var suerte := rng.randf()
	if l["esq_izq"] or l["esq_der"]:
		ElPaso.ladrillo(l, rng, 2 + int(suerte < 0.35))
	elif suerte < 0.07:
		Baldio.planea(l, rng)
	elif suerte < 0.2:
		_estilo(l, rng, [F.Layer.STUCCO, COLORES[rng.randi() % 5]])
		l.merge({"tipo": &"mural", "niveles": 1, "pb": 5.0, "alto": 3.2, "h": 5.9})
	elif suerte < 0.72:
		_estilo(l, rng, [F.Layer.BRICK_RED, ElPaso.ROJOS[rng.randi() % 3]] if rng.randf() < 0.7 else [F.Layer.BRICK_TAN, ElPaso.CAFES[rng.randi() % 3]])
		var niveles := 2 + int(rng.randf() < 0.35)
		l.merge({"tipo": &"vecindad", "niveles": niveles, "pb": 3.5, "alto": 3.3, "retiro": GALERIA, "h": 3.5 + (niveles - 1) * 3.3 + 1.2})
		l["cajas"] = [[0.0, l["ancho"], -GALERIA, -l["fondo"], l["h"]]]
	else:
		_estilo(l, rng, [F.Layer.STUCCO, COLORES[rng.randi() % 5]])
		l["fondo"] = minf(l["fondo"], 18.0)
		l.merge({"tipo": &"casita", "niveles": 1, "pb": 3.0, "alto": 3.0, "retiro": JARDIN, "flanco": 1.1, "h": 3.7, "tapa": 0.0,
			"cumbre": 1.9, "teja": Color(0.5, 0.42, 0.38)})
		l["cajas"] = [[1.1, l["ancho"] - 1.1, -JARDIN, -l["fondo"], l["h"]]]


static func _estilo(l: Dictionary, rng: RandomNumberGenerator, muro: Array) -> void:
	var madera := MADERAS[rng.randi() % MADERAS.size()]
	l["e"] = Fachada.estilo(muro, [F.Layer.SMOOTH, madera], Color(0.86, 0.83, 0.75), madera.darkened(0.25), {"luz": 0.25})


static func construye(f: F, l: Dictionary) -> void:
	if not l.has("e") or l["tipo"] in [&"ladrillo", &"bodega", &"torre"]:
		ElPaso.construye(f, l)
		return
	var rng := Casco.dado(l)
	var casa := Casco.retira(l)
	f.xf = casa["xf"]
	match l["tipo"]:
		&"mural":
			_mural(f, l, rng)
		&"vecindad":
			_vecindad(f, casa, rng)
		_:
			_casita(f, casa, rng)
			_patio(f, l)
	Casco.cierra(f, casa, rng, l["tipo"] != &"casita")
	f.xf = Transform3D.IDENTITY


static func _mural(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	Vanos.planta(f, l["e"], rng, l["ancho"], 0.0, l["pb"], 2.4, [[0.6, 1.7, "puerta"]])
	Casco.alzado(f, l, rng, [l["xf"], l["ancho"], true, 0.0, 0.0], {}, Remates.SENCILLA)
	Mural.pinta(f, 2.3, l["ancho"] - 0.5, 0.55, 4.6, 0.04, l["semilla"] % 97)


## Un cuarto por crujía, puerta y ventana, y la galería que los une en cada piso.
static func _vecindad(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var n := maxi(2, floori(ancho / 4.6))
	var paso := ancho / n
	var huecos := []
	for i in n:
		huecos.append([i * paso + 0.5, i * paso + 1.45, "puerta"])
		huecos.append([i * paso + 2.1, i * paso + 3.4, "ventana"])
	Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 2.35, huecos)
	Casco.alzado(f, l, rng, [l["xf"], ancho, true, 0.0, 0.0], {"crujia": 2.6, "vano": 1.15, "antepecho": 0.45,
		"dintel": 2.35, "hoja": "guillotina", "repison": 0.06}, Remates.TEXANA)
	C.pinta(f, l["e"]["adorno"])
	f.ambient(0.6, 1.0)
	for piso in range(1, l["niveles"]):
		var y: float = l["pb"] + (piso - 1) * l["alto"]
		C.saliente(f, 0.1, ancho - 0.1, y - 0.22, y + 0.02, 0.0, GALERIA - 0.2, "tblr")
		_baranda(f, 0.1, ancho - 0.1, y, GALERIA - 0.26)
	var techo: float = l["pb"] + (l["niveles"] - 1) * l["alto"] - 0.35
	for i in n + 1:
		C.barra(f, Vector3(clampf(i * paso, 0.2, ancho - 0.2), 0.0, GALERIA - 0.3), Vector3(clampf(i * paso, 0.2, ancho - 0.2), techo, GALERIA - 0.3), 0.15)
	f.paint(F.Layer.CORRUGATED, Color(0.62, 0.6, 0.56))
	f.quad(Vector3(0.0, techo, GALERIA), Vector3(ancho, techo, GALERIA), Vector3(ancho, techo + 0.45, 0.0), Vector3(0.0, techo + 0.45, 0.0))
	f.quad(Vector3(0.0, techo + 0.43, 0.0), Vector3(ancho, techo + 0.43, 0.0), Vector3(ancho, techo - 0.02, GALERIA), Vector3(0.0, techo - 0.02, GALERIA))


## Pasamanos con balaustres de una cara: la galería se ve siempre desde la calle.
static func _baranda(f: F, x0: float, x1: float, y: float, z: float) -> void:
	C.saliente(f, x0, x1, y + 0.92, y + 1.0, z - 0.04, z + 0.04, "tb")
	for i in floori((x1 - x0) / 0.32):
		C.pano(f, x0 + i * 0.32, x0 + i * 0.32 + 0.07, y, y + 0.93, z)


static func _casita(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var medio := ancho * 0.5
	Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 2.3, [[1.0, 2.5, "ventana"], [medio - 0.5, medio + 0.5, "puerta"], [ancho - 2.5, ancho - 1.0, "ventana"]])
	Casco.alzado(f, l, rng, [l["xf"], ancho, true, 0.0, 0.0], {}, Remates.CORDON)
	Kit.faldon(f, [0.0, ancho, -l["fondo"], 0.0], l["h"], l["cumbre"], 0.5, l["teja"])
	C.pinta(f, l["e"]["adorno"])
	f.ambient(0.6, 1.0)
	for i in 4:
		var x := lerpf(1.0, ancho - 1.0, i / 3.0)
		C.barra(f, Vector3(x, 0.0, 1.9), Vector3(x, 2.75, 1.9), 0.16)
	C.saliente(f, 0.8, ancho - 0.8, 2.6, 2.8, 1.8, 2.0, "tblr")
	_baranda(f, 1.0, medio - 0.9, 0.0, 1.9)
	_baranda(f, medio + 0.9, ancho - 1.0, 0.0, 1.9)
	f.paint(F.Layer.ROOF_TILE, l["teja"])
	f.quad(Vector3(0.6, 2.75, 2.3), Vector3(ancho - 0.6, 2.75, 2.3), Vector3(ancho - 0.6, 3.4, 0.0), Vector3(0.6, 3.4, 0.0))
	f.paint(F.Layer.SMOOTH, Color(0.4, 0.34, 0.28))
	f.quad(Vector3(0.6, 3.38, 0.0), Vector3(ancho - 0.6, 3.38, 0.0), Vector3(ancho - 0.6, 2.73, 2.3), Vector3(0.6, 2.73, 2.3))


## Jardincito de tierra con cerca de malla baja y andador a la puerta.
static func _patio(f: F, l: Dictionary) -> void:
	var ancho: float = l["ancho"]
	f.xf = l["xf"]
	f.paint(F.Layer.DIRT, Color(0.86, 0.82, 0.62))
	f.ambient(0.9, 0.9)
	C.encima(f, 0.2, ancho * 0.5 - 0.8, 0.03, -JARDIN, -0.2)
	C.encima(f, ancho * 0.5 + 0.8, ancho - 0.2, 0.03, -JARDIN, -0.2)
	f.paint(F.Layer.SMOOTH, Color(0.7, 0.72, 0.72), F.Mode.METAL, 180, 110)
	for tramo: Vector2 in [Vector2(0.2, ancho * 0.5 - 0.8), Vector2(ancho * 0.5 + 0.8, ancho - 0.2)]:
		_baranda(f, tramo.x, tramo.y, 0.05, -0.15)
