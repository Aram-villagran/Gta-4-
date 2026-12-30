extends RefCounted
## Centro de Juárez: comercio apretado de uno a tres niveles con marquesinas y neón,
## cantinas, farmacias y dentistas para el que cruza, y hoteles de cuatro a seis.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const Comercio := preload("res://scripts/corridor/lots/comercio.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")

const COLORES: Array[Color] = [Color(0.92, 0.88, 0.78), Color(0.25, 0.55, 0.62), Color(0.88, 0.55, 0.25),
	Color(0.8, 0.32, 0.28), Color(0.92, 0.76, 0.36), Color(0.6, 0.72, 0.56), Color(0.85, 0.6, 0.62), Color(0.7, 0.66, 0.6), Color(0.42, 0.4, 0.55)]
const GIROS: Array[StringName] = [&"tienda", &"tienda", &"tienda", &"tienda", &"cantina", &"farmacia", &"dentista"]


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var esquina: bool = l["esq_izq"] or l["esq_der"]
	var suerte := rng.randf()
	if suerte < 0.08 and not esquina:
		Baldio.planea(l, rng)
		return
	var muro := [F.Layer.STUCCO, COLORES[rng.randi() % COLORES.size()]]
	if rng.randf() < 0.18:
		muro = [F.Layer.BRICK_TAN, Color(0.95, 0.85, 0.75)]
	var adorno := [F.Layer.CONCRETE, Color(0.86, 0.84, 0.8)]
	if rng.randf() < 0.35:
		adorno = [F.Layer.STUCCO, (muro[1] as Color).lerp(Color(0.95, 0.93, 0.88), 0.75)]
	var marco := Color(0.72, 0.72, 0.7) if rng.randf() < 0.6 else Color(0.2, 0.18, 0.17)
	l["e"] = Fachada.estilo(muro, adorno, marco, COLORES[rng.randi() % COLORES.size()].darkened(0.5), {"luz": 0.25})
	l.merge({"tipo": &"comercio", "giro": GIROS[rng.randi() % GIROS.size()], "marquesina": 0.55,
		"niveles": 1 + mini(rng.randi() % 4, 2), "pb": 4.2, "alto": 3.3})
	if suerte > (0.8 if esquina else 0.95):
		l.merge({"tipo": &"hotel", "giro": &"hotel", "niveles": 4 + rng.randi() % 3, "pb": 5.85,
			"alto": Fachada.PISO, "marquesina": 1.0}, true)
	l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + 1.0


static func construye(f: F, l: Dictionary) -> void:
	if not l.has("e"):
		Baldio.construye(f, l)
		return
	var rng := Casco.dado(l)
	var hotel: bool = l["tipo"] == &"hotel"
	var p := {"crujia": 4.1, "vano": 2.2, "antepecho": 0.95, "dintel": 2.55, "hoja": "corrediza"}
	if hotel:
		p = {"crujia": 3.2, "vano": 1.6, "antepecho": 1.0, "salida": -0.04}
	elif rng.randf() < 0.4:
		p = {"crujia": 4.4, "vano": 2.5, "antepecho": 0.8, "dintel": 2.6, "hoja": "pareada", "repison": 0.07}
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		Comercio.planta_baja(f, l, rng, cara)
		Casco.alzado(f, l, rng, cara, p, Remates.CLASICA if hotel else Remates.SENCILLA)
		if cara[2]:
			_vistosa(f, l, rng, cara[1])
	Casco.cierra(f, l, rng)


## Lo que hace que una calle de Juárez se lea de lejos: banderas, copetes y espectaculares.
static func _vistosa(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float) -> void:
	var e: Dictionary = l["e"]
	if l["tipo"] == &"hotel":
		Rotulos.bandera(f, rng, "HOTEL", 1.1 if rng.randf() < 0.5 else ancho - 1.1, l["pb"] + 0.8, l["h"] - 0.8)
		return
	if l["niveles"] > 1 and l["giro"] == &"cantina":
		Rotulos.bandera(f, rng, ["BAR", "CLUB", "SALÓN"][rng.randi() % 3], ancho * 0.5, l["pb"] + 0.3, l["h"] - 0.5)
	if rng.randf() < 0.3:
		Fachada.copete(f, e["muro"], ancho * 0.5, ancho * 0.24, l["h"], 1.3)
	elif l["niveles"] < 3 and rng.randf() < 0.12:
		var x0 := ancho * 0.5 - 4.0
		Remates.anuncio(f, x0, x0 + 8.0, l["h"] - 0.8, -3.0, 3.0, [F.Layer.SMOOTH, Rotulos.FONDOS[rng.randi() % 4]])
		Rotulos.letras(f, [F.Layer.SMOOTH, Color(0.95, 0.94, 0.9)], Rotulos.nombre(rng, l["sector"], &"tienda"),
			ancho * 0.5, l["h"] + 1.8, -2.76, 1.1, 7.4)
