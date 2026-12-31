extends RefCounted
## Edificios de Chihuahua que se retiran de la banqueta: quintas de Paseo Bolívar con
## jardín y reja, plazas comerciales con cajones al frente y maquiladoras con andenes.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const Centro := preload("res://scripts/corridor/lots/chihuahua.gd")
const Comercio := preload("res://scripts/corridor/lots/comercio.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const RETIRO: Dictionary[StringName, float] = {&"quinta": 5.0, &"plaza": 13.0, &"maquila": 9.0}
const MARCAS: Array[Color] = [Color(0.1, 0.3, 0.55), Color(0.7, 0.16, 0.12), Color(0.12, 0.42, 0.36), Color(0.85, 0.5, 0.1)]
const PIZARRA := Color(0.34, 0.37, 0.42)


static func planea(l: Dictionary, rng: RandomNumberGenerator, tipo: StringName) -> void:
	var esquina: bool = l["esq_izq"] or l["esq_der"]
	l["fondo"] = l["predio"]
	var marca := MARCAS[rng.randi() % MARCAS.size()]
	match tipo:
		&"quinta":
			var muro := [F.Layer.ASHLAR, Centro.CANTERAS[rng.randi() % 3]] if rng.randf() < 0.45 else [F.Layer.STUCCO, Centro.ESTUCOS[rng.randi() % 8].lightened(0.25)]
			l.merge({"tipo": tipo, "niveles": 1 + int(rng.randf() < 0.7), "pb": 4.8, "alto": 4.3, "mansarda": rng.randf() < 0.6})
			l["e"] = Fachada.estilo(muro, [F.Layer.SMOOTH, Color(0.95, 0.9, 0.82)], Color(0.9, 0.88, 0.82), Centro.MADERAS[rng.randi() % 4])
		&"plaza":
			l.merge({"tipo": tipo, "niveles": 1 + int(rng.randf() < 0.4), "pb": 5.2, "alto": 3.6, "giro": &"tienda", "marquesina": 1.0})
			l["e"] = Fachada.estilo([F.Layer.STUCCO, Color(0.92, 0.88, 0.8)], [F.Layer.SMOOTH, marca], Color(0.3, 0.31, 0.32), Color(0.2, 0.2, 0.22))
		_:
			l.merge({"tipo": tipo, "niveles": 1, "pb": 8.0, "alto": 3.0})
			l["e"] = Fachada.estilo([F.Layer.CONCRETE, Color(0.92, 0.92, 0.9)], [F.Layer.SMOOTH, marca], Color(0.3, 0.32, 0.34), marca.darkened(0.4))
	l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + 1.1
	if esquina:
		return
	var r := RETIRO[tipo]
	l["retiro"] = r
	l["tapa"] = 0.0
	l["cajas"] = [[0.0, l["ancho"], -r, -l["fondo"], l["h"]]]
	if tipo == &"quinta":
		l["cajas"].append_array([[0.0, l["ancho"] * 0.5 - 1.2, 0.0, -0.4, 2.0], [l["ancho"] * 0.5 + 1.2, l["ancho"], 0.0, -0.4, 2.0]])


static func construye(f: F, l: Dictionary) -> void:
	var casa := Casco.retira(l)
	match l["tipo"]:
		&"quinta":
			_quinta(f, l, casa)
		&"plaza":
			_plaza(f, l, casa)
		_:
			_maquila(f, l, casa)
	f.xf = Transform3D.IDENTITY


static func _quinta(f: F, l: Dictionary, casa: Dictionary) -> void:
	casa["tipo"] = &"casona"
	Centro.construye(f, casa)
	f.xf = casa["xf"]
	var ancho: float = l["ancho"]
	var media := Vector2(ancho, casa["fondo"]) * 0.5
	if l["mansarda"]:
		f.paint(F.Layer.CONCRETE, PIZARRA)
		f.ambient(0.85, 1.0)
		var h: float = l["h"] - 0.1
		Kit.frustum(f, Vector3(media.x, h, -media.y), media - Vector2(0.5, 0.5), media - Vector2(2.0, 2.0), 2.8, true)
		for i in 3:
			var x := ancho * (0.2 + i * 0.3)
			C.pinta(f, l["e"]["adorno"])
			f.box(Vector3(x, h + 1.2, -1.7), Vector3(1.5, 2.3, 1.8), "bn")
			Vanos.vidrio(f, l["e"], i * 40, i == 1, x - 0.5, x + 0.5, h + 0.5, h + 2.0, -0.78)
	if not l.has("retiro"):
		return
	f.xf = l["xf"]
	var r: float = l["retiro"]
	f.paint(F.Layer.DIRT, Color(0.66, 0.86, 0.42))
	f.ambient(0.9, 0.9)
	C.encima(f, 0.3, media.x - 1.3, 0.12, -r, -0.3)
	C.encima(f, media.x + 1.3, ancho - 0.3, 0.12, -r, -0.3)
	_verja(f, l["e"], 0.3, media.x - 1.3)
	_verja(f, l["e"], media.x + 1.3, ancho - 0.3)


## Murete con machones y barrotes de un triángulo: la reja de las piezas cuesta el triple.
static func _verja(f: F, e: Dictionary, x0: float, x1: float) -> void:
	C.pinta(f, e["muro"])
	f.ambient(0.7, 1.0)
	f.box(Vector3((x0 + x1) * 0.5, 0.4, -0.2), Vector3(x1 - x0, 0.6, 0.26))
	for x: float in [x0, x1]:
		f.box(Vector3(x, 1.2, -0.2), Vector3(0.5, 2.2, 0.5))
	Kit.iron(f)
	f.box(Vector3((x0 + x1) * 0.5, 1.7, -0.2), Vector3(x1 - x0, 0.05, 0.05), "ew")
	for i in floori((x1 - x0) / 0.45):
		var x := x0 + (i + 0.5) * 0.45
		f.tri(Vector3(x - 0.04, 0.7, -0.2), Vector3(x + 0.04, 0.7, -0.2), Vector3(x, 2.0, -0.2))
		f.tri(Vector3(x + 0.04, 0.7, -0.2), Vector3(x - 0.04, 0.7, -0.2), Vector3(x, 2.0, -0.2))


static func _plaza(f: F, l: Dictionary, casa: Dictionary) -> void:
	var rng := Casco.dado(l)
	for cara: Array in Casco.calles(casa):
		f.xf = cara[0]
		Comercio.planta_baja(f, casa, rng, cara)
		Casco.alzado(f, casa, rng, cara, {"crujia": 4.4, "vano": 3.4, "antepecho": 0.7, "dintel": 2.9, "hoja": "corrediza", "repison": 0.0}, Remates.SENCILLA)
	f.xf = casa["xf"]
	Fachada.copete(f, l["e"]["adorno"], l["ancho"] * 0.5, 4.0, l["h"], 1.4)
	Casco.cierra(f, casa, rng)
	if not l.has("retiro"):
		return
	f.xf = l["xf"]
	Baldio.cajones(f, 0.6, l["ancho"] - 0.6, -6.6, -1.2)
	# Tótem de la plaza en la orilla de la banqueta.
	C.pinta(f, l["e"]["adorno"])
	f.ambient(0.8, 1.0)
	f.box(Vector3(1.4, 4.0, -0.9), Vector3(1.8, 8.0, 0.5), "b")
	for i in 4:
		f.paint(F.Layer.SMOOTH, Rotulos.FONDOS[(i + l["semilla"]) % 7].lightened(0.15), F.Mode.LAMP, 0, 60)
		C.pano(f, 0.65, 2.15, 2.6 + i * 1.25, 3.65 + i * 1.25, -0.62)


## Maquiladora: caja de concreto con franja de color, oficina de vidrio y andenes.
static func _maquila(f: F, l: Dictionary, casa: Dictionary) -> void:
	var rng := Casco.dado(l)
	var e: Dictionary = l["e"]
	for cara: Array in Casco.calles(casa):
		f.xf = cara[0]
		var ancho: float = cara[1]
		var n := maxi(2, floori(ancho / 5.5))
		var huecos := []
		for i in n:
			var x := (i + 0.5) * ancho / n
			huecos.append([x - 1.7, x + 1.7, "local" if i == 0 else ("cortina" if i % 3 > 0 else "ventana")])
		Vanos.planta(f, e, rng, ancho, 0.0, l["pb"], 3.6, huecos)
		Casco.alzado(f, casa, rng, cara, {}, Remates.SENCILLA)
		C.pinta(f, e["adorno"])
		C.saliente(f, 0.0, ancho, 6.3, 7.1, 0.0, 0.05, "tb")
		for i in n:
			Vanos.vidrio(f, e, i * 17, rng.randf() < 0.4, i * ancho / n + 0.5, (i + 1) * ancho / n - 0.5, 4.7, 5.7, 0.03)
		for i in n + 1:
			Fachada.pilastra(f, e["muro"], clampf(i * ancho / n, 0.3, ancho - 0.3), 0.0, l["h"] - 0.4, 0.45, 0.14)
	Casco.cierra(f, casa, rng)
	f.xf = casa["xf"]
	for i in 3:
		Remates.clima(f, Vector3(l["ancho"] * (0.2 + i * 0.3), l["h"] - Casco.PRETIL, -casa["fondo"] * 0.5), 2.0)
