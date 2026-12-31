extends RefCounted
## Torres de vidrio del Periférico: zócalo comercial, piel de cristal por piso con losas a
## la vista, marco blanco o costillas verticales y remate técnico.

const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const CRISTALES: Array[Color] = [Color(0.34, 0.52, 0.62), Color(0.30, 0.46, 0.46), Color(0.42, 0.48, 0.56), Color(0.24, 0.36, 0.48)]
const PB := 6.0


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var cristal := CRISTALES[rng.randi() % CRISTALES.size()]
	var blanco := [F.Layer.SMOOTH, Color(0.9, 0.9, 0.88)]
	l.merge({"tipo": &"torre", "niveles": rng.randi_range(9, 19) if l["avenida"] else rng.randi_range(5, 10),
		"pb": PB, "alto": Fachada.PISO, "costillas": rng.randf() < 0.5})
	l["e"] = Fachada.estilo([F.Layer.SMOOTH, cristal.lightened(0.15)], blanco, Color(0.2, 0.22, 0.24), Color(0.2, 0.22, 0.24),
		{"vidrio": cristal, "base": [F.Layer.ASHLAR, Color(0.8, 0.78, 0.76)], "ciego": [F.Layer.CONCRETE, Color(0.78, 0.78, 0.76)]})
	l["h"] = PB + (l["niveles"] - 1) * l["alto"] + 1.4


static func construye(f: F, l: Dictionary) -> void:
	var rng := Casco.dado(l)
	var e: Dictionary = l["e"]
	for lado in 4:
		var ancho: float = l["ancho"] if lado % 2 == 0 else l["fondo"]
		var calle: bool = lado == C.FRENTE or (lado == C.DERECHA and l["esq_der"]) or (lado == C.IZQUIERDA and l["esq_izq"])
		f.xf = C.cara(l["xf"], l["ancho"], l["fondo"], lado)
		var desde := 0
		if calle:
			_zocalo(f, e, rng, ancho)
		else:
			var vecino: float = 0.0 if lado == C.ATRAS else l["vec_der" if lado == C.DERECHA else "vec_izq"][0]
			desde = clampi(ceili((vecino - PB) / l["alto"]), 0, l["niveles"] - 1)
			C.pinta(f, e["ciego"])
			f.ambient(0.6, 1.0)
			C.pano(f, 0.0, ancho, 0.0, PB + desde * l["alto"], 0.0)
		_piel(f, l, rng, ancho, desde)
	f.xf = l["xf"]
	_remate(f, l)
	f.xf = Transform3D.IDENTITY


static func _zocalo(f: F, e: Dictionary, rng: RandomNumberGenerator, ancho: float) -> void:
	var n := maxi(2, roundi(ancho / 5.0))
	var huecos := []
	for i in n:
		huecos.append([i * ancho / n + 0.4, (i + 1) * ancho / n - 0.4, "local" if i == n / 2 else "aparador"])
	Vanos.planta(f, e, rng, ancho, 0.0, PB, 4.4, huecos)
	Remates.marquesina(f, e["adorno"], ancho * 0.3, ancho * 0.7, 4.5, 2.2)


## Cristal en una lámina por crujía y piso; las losas y las costillas dan el relieve.
static func _piel(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, desde: int) -> void:
	var e: Dictionary = l["e"]
	var n := maxi(3, roundi(ancho / 4.2))
	var y0: float = PB + desde * l["alto"]
	var tope: float = l["h"] - 1.4
	for k in range(desde, l["niveles"] - 1):
		var y: float = PB + k * l["alto"]
		for i in n:
			Vanos.vidrio(f, e, rng.randi() & 255, rng.randf() < 0.14, i * ancho / n, (i + 1) * ancho / n, y, y + l["alto"], 0.0)
		C.pinta(f, e["adorno"] if not l["costillas"] else e["marco"])
		f.ambient(0.85, 1.0)
		C.saliente(f, 0.0, ancho, y - 0.12, y + 0.34, 0.0, 0.16, "tb")
	C.pinta(f, e["adorno"] if l["costillas"] else e["marco"])
	for i in n + 1:
		var x := clampf(i * ancho / n, 0.2, ancho - 0.2)
		var medio := 0.2 if l["costillas"] else 0.07
		C.saliente(f, x - medio, x + medio, y0, tope, 0.0, 0.42 if l["costillas"] else 0.1, "lr")
	C.pinta(f, e["adorno"])
	f.ambient(0.9, 1.0)
	C.saliente(f, 0.0, ancho, tope, l["h"], 0.0, 0.45, "tblr")


static func _remate(f: F, l: Dictionary) -> void:
	var y: float = l["h"] - Casco.PRETIL
	var c := Vector3(l["ancho"] * 0.5, y, -l["fondo"] * 0.5)
	Remates.azotea(f, l["e"]["ciego"], l["ancho"], l["fondo"], y, l["h"])
	C.pinta(f, l["e"]["ciego"])
	f.ambient(0.7, 1.0)
	f.box(c + Vector3(0.0, 1.9, 0.0), Vector3(l["ancho"] * 0.5, 3.8, l["fondo"] * 0.45))
	Remates.clima(f, c + Vector3(l["ancho"] * 0.36, 0.0, 3.0), 2.2)
	Remates.antena(f, c + Vector3(0.0, 3.8, 0.0), 6.0)
