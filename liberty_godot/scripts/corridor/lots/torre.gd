extends RefCounted
## Torres de 10 a 20 niveles junto a la plaza San Jacinto: basamento de piedra a doble
## altura, fuste de ladrillo o concreto con machones corridos y corona remetida.

const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var piedra := [F.Layer.ASHLAR, Color(0.96, 0.92, 0.85)]
	var deco := rng.randf() < 0.6
	var muro := [F.Layer.BRICK_TAN, Color(0.95, 0.84, 0.72)] if deco else [F.Layer.CONCRETE, Color(0.86, 0.84, 0.8)]
	var faja := [F.Layer.BRICK_TAN, Color(0.72, 0.6, 0.5)] if deco else [F.Layer.SMOOTH, Color(0.13, 0.19, 0.22)]
	l.merge({"tipo": &"torre", "giro": &"tienda", "deco": deco, "niveles": 10 + rng.randi() % 11,
		"pb": 8.85, "alto": Fachada.PISO, "marquesina": 0.0})
	l["e"] = Fachada.estilo(muro, piedra, Color(0.18, 0.16, 0.14), Color(0.3, 0.2, 0.12),
		{"base": piedra, "antepecho": faja, "luz": 0.24})
	l["h"] = l["pb"] + (l["niveles"] - 2) * l["alto"] + 1.5


static func construye(f: F, l: Dictionary) -> void:
	var rng := Casco.dado(l)
	var e: Dictionary = l["e"]
	var caras := Casco.calles(l)
	for cara: Array in caras:
		f.xf = cara[0]
		_basamento(f, l, rng, cara[1])
		_fuste(f, l, rng, cara[1], 0, 6.2)
	for lado: int in [C.DERECHA, C.ATRAS, C.IZQUIERDA]:
		if (lado == C.DERECHA and l["esq_der"]) or (lado == C.IZQUIERDA and l["esq_izq"]):
			continue
		var ancho: float = l["ancho"] if lado == C.ATRAS else l["fondo"]
		var vecino: float = 0.0 if lado == C.ATRAS else l["vec_der" if lado == C.DERECHA else "vec_izq"][0]
		var ciegos := clampi(ceili((vecino - l["pb"]) / l["alto"]), 0, l["niveles"] - 2)
		f.xf = C.cara(l["xf"], l["ancho"], l["fondo"], lado)
		C.pinta(f, e["ciego"])
		f.ambient(0.5, 1.0)
		C.pano(f, 0.0, ancho, 0.0, l["pb"] + ciegos * l["alto"], 0.0)
		_fuste(f, l, rng, ancho, ciegos, 16.0)
	f.xf = l["xf"]
	_corona(f, l)
	f.xf = Transform3D.IDENTITY


static func _basamento(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float) -> void:
	var e: Dictionary = l["e"]
	var n := maxi(2, roundi(ancho / 7.0))
	var crujia := ancho / n
	var huecos := []
	for i in n:
		var medio := crujia * 0.5 - 0.6
		var x := (i + 0.5) * crujia
		huecos.append([x - medio, x + medio, "puerta" if i == n / 2 and medio < 1.4 else "aparador"])
	Vanos.planta(f, e, rng, ancho, 0.0, 5.0, 3.9, huecos)
	Vanos.trama(f, _de_piedra(e), rng, ancho, 5.0, 1, l["pb"] - 5.0, {"n": n, "vano": crujia - 1.2,
		"antepecho": 0.5, "dintel": 3.1, "hoja": "corrediza"})
	for i in n + 1:
		Fachada.pilastra(f, e["adorno"], clampf(i * crujia, 0.45, ancho - 0.45), 0.0, l["pb"] - 0.3, 0.8, 0.16)


static func _de_piedra(e: Dictionary) -> Dictionary:
	var out := e.duplicate()
	out["muro"] = e["base"]
	out.erase("antepecho")
	return out


## Pisos tipo desde el nivel `desde`, con su cornisa de arranque y de remate.
static func _fuste(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, desde: int, crujia: float) -> void:
	var e: Dictionary = l["e"]
	var pisos: int = l["niveles"] - 2 - desde
	var n := maxi(2, roundi(ancho / crujia))
	if pisos > 0:
		Fachada.columnas(f, e, rng, ancho, l["pb"] + desde * l["alto"], pisos, {"n": n, "vano": ancho / n - (1.3 if l["deco"] else 0.75),
			"antepecho": 1.05, "salida": -0.1, "riel": l["deco"]})
	C.pinta(f, e["muro"])
	f.ambient(0.9, 1.0)
	C.pano(f, 0.0, ancho, l["h"] - 1.5, l["h"], 0.0)
	Remates.cornisa(f, e["adorno"], ancho, l["h"] - 1.35, Remates.TEXANA if l["deco"] else Remates.SENCILLA, 1.0, 1.0)
	if desde == 0:
		Remates.cornisa(f, e["adorno"], ancho, l["pb"] - 0.36, Remates.SENCILLA, 1.0, 1.0)


## Azotea con cuarto de máquinas remetido, tanque o mástil con luz roja.
static func _corona(f: F, l: Dictionary) -> void:
	var e: Dictionary = l["e"]
	var y: float = l["h"] - Casco.PRETIL
	var centro := Vector3(l["ancho"] * 0.5, 0.0, -l["fondo"] * 0.5)
	Remates.azotea(f, e["ciego"], l["ancho"], l["fondo"], y, l["h"])
	C.pinta(f, e["muro"])
	f.ambient(0.6, 1.0)
	f.box(centro + Vector3(0.0, y + 2.2, 0.0), Vector3(l["ancho"] * 0.55, 4.4, l["fondo"] * 0.5))
	C.pinta(f, e["adorno"])
	f.box(centro + Vector3(0.0, y + 4.55, 0.0), Vector3(l["ancho"] * 0.55 + 0.5, 0.3, l["fondo"] * 0.5 + 0.5), "")
	Remates.antena(f, centro + Vector3(0.0, y + 4.7, 0.0), 7.0)
	f.paint(F.Layer.SMOOTH, Color(1.0, 0.1, 0.05), F.Mode.LAMP, 0, 255)
	f.box(centro + Vector3(0.0, y + 11.8, 0.0), Vector3(0.3, 0.3, 0.3))
