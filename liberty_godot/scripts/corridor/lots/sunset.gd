extends RefCounted
## Sunset Heights: casas victorianas en terraza sobre muro de piedra, con mirador
## ochavado, hastial, porche de columnas y techo de cuatro aguas.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const TERRAZA := 0.9
const JARDIN := 5.5
const PASTELES: Array[Color] = [Color(0.72, 0.8, 0.78), Color(0.93, 0.86, 0.68), Color(0.82, 0.68, 0.62), Color(0.68, 0.74, 0.84), Color(0.94, 0.92, 0.86)]
const TEJAS: Array[Color] = [Color(0.36, 0.34, 0.36), Color(0.5, 0.3, 0.24), Color(0.3, 0.36, 0.34)]
const BLANCO := Color(0.95, 0.93, 0.87)


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.05 and not (l["esq_izq"] or l["esq_der"]):
		Baldio.planea(l, rng)
		return
	var muro := [F.Layer.STUCCO, PASTELES[rng.randi() % PASTELES.size()]]
	if rng.randf() < 0.35:
		muro = [F.Layer.BRICK_RED, Color(0.95, 0.82, 0.76)]
	l["e"] = Fachada.estilo(muro, [F.Layer.SMOOTH, BLANCO], BLANCO, Color(0.32, 0.17, 0.12), {"luz": 0.3})
	l["fondo"] = minf(l["predio"], 20.0)
	var niveles := 2 if rng.randf() < 0.75 else 1
	var flanco := 1.6 if l["ancho"] > 11.0 else 0.7
	l.merge({"tipo": &"victoriana", "niveles": niveles, "pb": 3.5, "alto": 3.3, "retiro": JARDIN, "flanco": flanco,
		"cumbre": 3.4, "teja": TEJAS[rng.randi() % TEJAS.size()], "tapa": 0.0, "zurda": rng.randf() < 0.5})
	l["h"] = TERRAZA + 3.5 + (niveles - 1) * 3.3 + 0.8
	l["cajas"] = [[0.0, l["ancho"], 0.0, -JARDIN, TERRAZA], [flanco, l["ancho"] - flanco, -JARDIN, -l["fondo"], l["h"]]]


static func construye(f: F, l: Dictionary) -> void:
	if not l.has("e"):
		Baldio.construye(f, l)
		return
	var rng := Casco.dado(l)
	var casa := Casco.retira(l)
	casa["xf"] = (casa["xf"] as Transform3D).translated_local(Vector3(0.0, TERRAZA, 0.0))
	casa["h"] = l["h"] - TERRAZA
	var ancho: float = casa["ancho"]
	# El mirador a un lado y el porche con la puerta al otro.
	var bx := 2.4 if l["zurda"] else ancho - 2.4
	var px := Vector2(4.5, ancho) if l["zurda"] else Vector2(0.0, ancho - 4.5)
	var puerta := (px.x + px.y) * 0.5
	f.xf = casa["xf"]
	var huecos := [[puerta - 0.55, puerta + 0.55, "puerta"]]
	if px.y - px.x > 5.5:
		huecos = [[px.x + 0.5, px.x + 1.7, "ventana"], huecos[0], [px.y - 1.7, px.y - 0.5, "ventana"]]
	Vanos.planta(f, casa["e"], rng, ancho, 0.0, casa["pb"], 2.5, huecos)
	Casco.alzado(f, casa, rng, [casa["xf"], ancho, true, 0.0, 0.0], {"crujia": 2.7, "vano": 1.1, "antepecho": 0.7,
		"dintel": 2.6, "hoja": "guillotina", "repison": 0.08}, Remates.CORDON)
	Kit.faldon(f, [0.0, ancho, -casa["fondo"], 0.0], casa["h"], casa["cumbre"], 0.55, casa["teja"])
	_mirador(f, casa, bx)
	_porche(f, casa, px, puerta)
	f.paint(F.Layer.BRICK_RED, Color(0.8, 0.68, 0.62))
	f.box(Vector3(ancho - bx, casa["h"] + 1.9, -casa["fondo"] * 0.6), Vector3(0.9, 4.2, 0.7), "b")
	Casco.cierra(f, casa, rng, false)
	_terraza(f, l, puerta + l["flanco"])
	f.xf = Transform3D.IDENTITY


## Tres caras con ventana por piso y hastial de madera arriba.
static func _mirador(f: F, l: Dictionary, x: float) -> void:
	var e: Dictionary = l["e"]
	var h: float = l["h"]
	var plan := [Vector2(-1.8, 0.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(1.8, 0.0)]
	var base := f.xf
	for i in 3:
		var a: Vector2 = plan[i]
		var b: Vector2 = plan[i + 1]
		var largo := a.distance_to(b)
		f.xf = base * Transform3D(Basis(Vector3.UP, atan2(b.x - a.x, b.y - a.y) - PI * 0.5), Vector3(x + a.x, 0.0, a.y))
		C.pinta(f, e["muro"])
		f.ambient(0.6, 1.0)
		C.pano(f, 0.0, largo, 0.0, h, 0.0)
		for piso in l["niveles"]:
			var y: float = 0.8 + piso * l["pb"]
			C.pinta(f, e["adorno"])
			C.saliente(f, 0.14, largo - 0.14, y - 0.16, y + 1.9, 0.0, 0.05, "tb")
			Vanos.vidrio(f, e, l["semilla"] % 200 + i * 9 + piso, (l["semilla"] + piso) % 3 == 0, 0.26, largo - 0.26, y, y + 1.74, 0.06)
	f.xf = base
	_hastial(f, l, x, h)


static func _hastial(f: F, l: Dictionary, x: float, h: float) -> void:
	var e: Dictionary = l["e"]
	var fondo := -4.0
	var a := Vector3(x - 2.4, h - 0.1, 1.5)
	var b := Vector3(x + 2.4, h - 0.1, 1.5)
	var p := Vector3(x, h + 3.0, 1.5)
	var atras := Vector3(0.0, 0.0, fondo - 1.5)
	f.paint(F.Layer.ROOF_TILE, l["teja"])
	f.ambient(0.95, 1.0)
	f.quad(b, b + atras, p + atras, p)
	f.quad(a + atras, a, p, p + atras)
	C.pinta(f, e["adorno"])
	f.ambient(0.6, 1.0)
	C.debajo(f, a.x, b.x, a.y, 0.0, 1.5)
	f.tri(a + Vector3(0, 0, -0.35), b + Vector3(0, 0, -0.35), p + Vector3(0, 0, -0.35))
	for q: Vector3 in [a, b]:
		f.beam(q, p, 0.12, 0.3)
	Vanos.vidrio(f, e, 31, false, x - 0.45, x + 0.45, h + 0.7, h + 1.7, 1.17)


static func _porche(f: F, l: Dictionary, px: Vector2, puerta: float) -> void:
	C.pinta(f, l["e"]["adorno"])
	f.ambient(0.6, 1.0)
	var n := maxi(2, roundi((px.y - px.x) / 2.4))
	for i in n + 1:
		var x := clampf(lerpf(px.x, px.y, float(i) / n), px.x + 0.15, px.y - 0.15)
		f.beam(Vector3(x, 0.0, 2.1), Vector3(x, 2.75, 2.1), 0.26, 0.26, Vector3.UP, 0.7)
	C.saliente(f, px.x, px.y, 2.75, 3.0, 1.95, 2.25, "tblr")
	for tramo: Vector2 in [Vector2(px.x + 0.1, puerta - 0.8), Vector2(puerta + 0.8, px.y - 0.1)]:
		if tramo.y - tramo.x < 0.8:
			continue
		C.saliente(f, tramo.x, tramo.y, 0.8, 0.88, 2.06, 2.14, "tb")
		for i in floori((tramo.y - tramo.x) / 0.6):
			C.pano(f, tramo.x + i * 0.6 + 0.2, tramo.x + i * 0.6 + 0.36, 0.05, 0.8, 2.1)
	f.paint(F.Layer.ROOF_TILE, l["teja"])
	f.quad(Vector3(px.x - 0.2, 2.95, 2.5), Vector3(px.y + 0.2, 2.95, 2.5), Vector3(px.y + 0.2, 3.5, 0.0), Vector3(px.x - 0.2, 3.5, 0.0))
	f.paint(F.Layer.SMOOTH, Color(0.6, 0.72, 0.72))
	f.ambient(0.6, 0.7)
	C.debajo(f, px.x - 0.2, px.y + 0.2, 2.94, 0.0, 2.5)


## Muro de contención de piedra, jardín y escalinata a la puerta.
static func _terraza(f: F, l: Dictionary, x: float) -> void:
	var ancho: float = l["ancho"]
	f.xf = l["xf"]
	f.paint(F.Layer.ROCK, Color(0.86, 0.78, 0.66))
	f.ambient(0.6, 1.0)
	C.pano(f, 0.0, x - 0.9, 0.0, TERRAZA + 0.1, 0.0)
	C.pano(f, x + 0.9, ancho, 0.0, TERRAZA + 0.1, 0.0)
	C.encima(f, 0.0, x - 0.9, TERRAZA + 0.1, -0.3, 0.0)
	C.encima(f, x + 0.9, ancho, TERRAZA + 0.1, -0.3, 0.0)
	C.canto_izq(f, 0.0, 0.0, TERRAZA, -l["fondo"], 0.0)
	C.canto_der(f, ancho, 0.0, TERRAZA, -l["fondo"], 0.0)
	f.paint(F.Layer.DIRT, Color(0.6, 0.82, 0.4))
	f.ambient(0.9, 0.9)
	C.encima(f, 0.0, x - 0.9, TERRAZA, -l["fondo"], -0.3)
	C.encima(f, x + 0.9, ancho, TERRAZA, -l["fondo"], -0.3)
	f.paint(F.Layer.CONCRETE, Color(0.86, 0.83, 0.77))
	C.encima(f, x - 0.9, x + 0.9, TERRAZA, -JARDIN - 1.0, -1.2)
	for i in 5:
		C.saliente(f, x - 0.9, x + 0.9, i * 0.18, (i + 1) * 0.18, -1.2, -i * 0.3, "t")
