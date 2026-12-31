extends RefCounted
## Orillas de las tres ciudades: casas bajas con barda y cochera, talleres de cortina y
## bodegas de lámina a dos aguas.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const COLORES: Array[Color] = [Color(0.93, 0.9, 0.82), Color(0.85, 0.62, 0.42), Color(0.62, 0.74, 0.72),
	Color(0.88, 0.76, 0.5), Color(0.75, 0.5, 0.45), Color(0.72, 0.7, 0.66)]
const JARDIN := 4.5


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var suerte := rng.randf()
	if suerte < 0.1 and not (l["esq_izq"] or l["esq_der"]):
		Baldio.planea(l, rng)
		return
	edificio(l, rng, suerte)


## `suerte` elige: casa (< 0.55), taller (< 0.8) o nave.
static func edificio(l: Dictionary, rng: RandomNumberGenerator, suerte: float) -> void:
	var color := COLORES[rng.randi() % COLORES.size()]
	var muro := [F.Layer.STUCCO, color]
	if l["sector"] == 3 and rng.randf() < 0.5:
		muro = [F.Layer.BRICK_TAN, Color(0.95, 0.86, 0.76)]
	l["e"] = Fachada.estilo(muro, [F.Layer.CONCRETE, Color(0.82, 0.8, 0.76)], Color(0.75, 0.74, 0.7), color.darkened(0.6))
	l["fondo"] = minf(l["fondo"], 22.0)
	if suerte < 0.55:
		l.merge({"tipo": &"casa", "niveles": 1 + int(rng.randf() < 0.3), "pb": 3.0, "alto": 2.9})
		l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + 0.95
		l["tapa"] = 2.0
		l["cajas"] = [[0.0, l["ancho"] - 3.6, 0.0, -0.25, 2.1], [0.0, l["ancho"], -JARDIN, -l["fondo"], l["h"]]]
	elif suerte < 0.8:
		l.merge({"tipo": &"taller", "niveles": 1, "pb": 4.6, "alto": 3.0, "h": 5.4})
	else:
		l.merge({"tipo": &"nave", "niveles": 1, "pb": 5.2, "alto": 3.0, "h": 6.6, "fondo": l["predio"], "tapa": 0.0}, true)
		l["e"]["ciego"] = [F.Layer.CORRUGATED, color.lerp(Color(0.8, 0.82, 0.84), 0.5)]


static func construye(f: F, l: Dictionary) -> void:
	if not l.has("e"):
		Baldio.construye(f, l)
		return
	var rng := Casco.dado(l)
	match l["tipo"]:
		&"casa":
			_casa(f, l, rng)
		&"taller":
			_taller(f, l, rng)
		_:
			_nave(f, l, rng)
	f.xf = Transform3D.IDENTITY


## Casa al fondo de un patio: barda con reja, cochera techada y ventanas con repisón.
static func _casa(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var casa := l.duplicate()
	casa["xf"] = (l["xf"] as Transform3D).translated_local(Vector3(0.0, 0.0, -JARDIN))
	casa["fondo"] = l["fondo"] - JARDIN
	casa["esq_izq"] = false
	casa["esq_der"] = false
	for v: StringName in [&"vec_izq", &"vec_der"]:
		casa[v] = [l[v][0], l[v][1] - JARDIN]
	f.xf = l["xf"]
	Fachada.barda(f, [l["e"]["muro"][0], (l["e"]["muro"][1] as Color).lightened(0.15)], 0.0, ancho - 3.6, 2.1)
	_reja(f, ancho - 3.5, ancho - 0.1)
	f.xf = casa["xf"]
	var huecos := [[1.0, 2.6, "ventana"], [ancho * 0.45, ancho * 0.45 + 1.0, "puerta"], [ancho - 3.5, ancho - 0.6, "cortina"]]
	if ancho > 12.0:
		huecos.insert(2, [ancho * 0.45 + 1.7, ancho * 0.45 + 3.2, "ventana"])
	if ancho > 15.0:
		huecos.insert(1, [ancho * 0.45 - 2.9, ancho * 0.45 - 1.2, "ventana"])
	Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 2.3, huecos)
	Casco.alzado(f, casa, rng, [casa["xf"], ancho, true, 0.0, 0.0], {"crujia": 4.2, "vano": 1.7, "antepecho": 0.9,
		"dintel": 2.2, "hoja": "corrediza", "repison": 0.08}, Remates.CORDON)
	Remates.marquesina(f, l["e"]["adorno"], ancho - 3.9, ancho - 0.1, 2.35, JARDIN - 0.6)
	Casco.cierra(f, casa, rng)


static func _reja(f: F, x0: float, x1: float) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.16, 0.13, 0.12), F.Mode.METAL, 60, 150)
	f.ambient(0.7, 0.95)
	for y: float in [0.15, 1.1, 2.0]:
		C.saliente(f, x0, x1, y, y + 0.06, -0.04, 0.0, "t")
	for i in 10:
		var x := lerpf(x0, x1 - 0.04, i / 9.0)
		C.pano(f, x, x + 0.04, 0.1, 2.15, 0.01)


static func _taller(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		var ancho: float = cara[1]
		var n := maxi(1, floori(ancho / 5.0))
		var huecos := []
		for i in n:
			var x := (i + 0.5) * ancho / n
			if cara[2] or i % 2 == 0:
				huecos.append([x - 1.8, x + 1.8, "cortina" if cara[2] else "ventana"])
		Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 3.3, huecos)
		Casco.alzado(f, l, rng, cara, {}, Remates.SENCILLA)
		if cara[2]:
			_letrero(f, l, rng, ancho, 3.5)
	Casco.cierra(f, l, rng)


static func _letrero(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, y: float) -> void:
	var lista: Array = Rotulos.ORILLA[&"texano" if l["sector"] == 3 else &"taller"]
	Rotulos.letras(f, [F.Layer.SMOOTH, Rotulos.FONDOS[rng.randi() % 4]], lista[rng.randi() % lista.size()],
		ancho * 0.5, y, 0.04, 0.8, ancho - 2.0)


## Bodega de lámina: portón corredizo, franja translúcida y canalón.
static func _nave(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var e: Dictionary = l["e"]
	f.xf = (l["xf"] as Transform3D).translated_local(Vector3(0.4, 0.0, -0.4))
	Baldio.nave(f, e["ciego"], ancho - 0.8, l["fondo"] - 1.0, l["pb"], l["h"])
	var x := ancho * rng.randf_range(0.35, 0.6)
	f.paint(F.Layer.SMOOTH, Color(0.25, 0.27, 0.28), F.Mode.METAL, 60, 150)
	C.saliente(f, x - 2.6, x + 2.6, 4.05, 4.25, 0.0, 0.2)
	f.paint(F.Layer.SHUTTER, Color(0.62, 0.64, 0.64))
	f.ambient(0.5, 0.95)
	C.saliente(f, x - 2.2, x + 2.2, 0.05, 4.05, 0.0, 0.12, "tlr")
	C.pinta(f, e["puerta"])
	C.saliente(f, x + 2.7, x + 3.6, 0.0, 2.1, 0.0, 0.06, "tlr")
	for k: float in [0.12, 0.8]:
		Vanos.vidrio(f, e, 3, rng.randf() < 0.3, ancho * k, ancho * k + 1.4, 3.0, 3.8, 0.03)
	_letrero(f, l, rng, ancho, 4.45)
