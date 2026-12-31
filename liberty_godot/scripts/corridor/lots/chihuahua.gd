extends RefCounted
## Centro de Chihuahua: casonas de cantera y estuco con ventanas altas, comercio con
## marquesina y uno que otro edificio de los setenta.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const Comercio := preload("res://scripts/corridor/lots/comercio.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const ESTUCOS: Array[Color] = [Color(0.86, 0.68, 0.42), Color(0.78, 0.45, 0.32), Color(0.9, 0.84, 0.7),
	Color(0.55, 0.66, 0.7), Color(0.66, 0.7, 0.52), Color(0.94, 0.92, 0.86), Color(0.82, 0.58, 0.52), Color(0.7, 0.55, 0.4)]
const CANTERAS: Array[Color] = [Color(1.0, 0.84, 0.74), Color(1.0, 0.93, 0.8), Color(0.95, 0.78, 0.66)]
const MADERAS: Array[Color] = [Color(0.26, 0.13, 0.07), Color(0.13, 0.22, 0.17), Color(0.34, 0.2, 0.11), Color(0.12, 0.16, 0.24)]


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	edificio(l, rng, rng.randf())


## `suerte` elige el tipo: setentero en lo bajo, casona a la mitad y comercio arriba.
static func edificio(l: Dictionary, rng: RandomNumberGenerator, suerte: float) -> void:
	var esquina: bool = l["esq_izq"] or l["esq_der"]
	var cantera := [F.Layer.ASHLAR, CANTERAS[rng.randi() % CANTERAS.size()]]
	var estuco := [F.Layer.STUCCO, ESTUCOS[rng.randi() % ESTUCOS.size()]]
	var madera := MADERAS[rng.randi() % MADERAS.size()]
	l["giro"] = [&"tienda", &"tienda", &"tienda", &"tienda", &"farmacia", &"cantina"][rng.randi() % 6]
	if suerte < (0.2 if esquina else 0.1):
		_setentero(l, rng)
	elif suerte < 0.55:
		l.merge({"tipo": &"casona", "niveles": 1 + rng.randi() % 2, "pb": 4.7, "alto": 4.3})
		l["e"] = Fachada.estilo(cantera if rng.randf() < 0.3 else estuco, cantera, madera.lightened(0.1), madera, {"cortina": Color(0.5, 0.5, 0.48)})
	else:
		l.merge({"tipo": &"comercio", "niveles": 1 + rng.randi() % 3, "pb": 4.4, "alto": 3.5, "marquesina": 0.6})
		l["e"] = Fachada.estilo(estuco, cantera, Color(0.82, 0.8, 0.74) if rng.randf() < 0.5 else madera, madera)
	l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + 1.05


static func _setentero(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var claro: Color = [Color(0.88, 0.84, 0.76), Color(0.75, 0.6, 0.48), Color(0.62, 0.66, 0.66)][rng.randi() % 3]
	l.merge({"tipo": &"setentero", "niveles": 4 + rng.randi() % 5, "pb": 5.85, "alto": Fachada.PISO, "marquesina": 1.0, "giro": &"tienda"}, true)
	l["e"] = Fachada.estilo([F.Layer.STUCCO, claro], [F.Layer.CONCRETE, Color(0.8, 0.78, 0.74)], Color(0.55, 0.55, 0.54),
		Color(0.2, 0.2, 0.2), {"antepecho": [F.Layer.SMOOTH, [Color(0.16, 0.34, 0.4), Color(0.6, 0.3, 0.16), Color(0.7, 0.68, 0.6)][rng.randi() % 3]]})


static func construye(f: F, l: Dictionary) -> void:
	if not l.has("e"):
		Baldio.construye(f, l)
		return
	var rng := Casco.dado(l)
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		match l["tipo"]:
			&"casona":
				_casona(f, l, rng, cara)
			&"setentero":
				Comercio.planta_baja(f, l, rng, cara)
				Casco.alzado(f, l, rng, cara, {"crujia": 3.0, "vano": 2.3, "antepecho": 1.0, "salida": 0.03}, Remates.SENCILLA)
			_:
				Comercio.planta_baja(f, l, rng, cara)
				Casco.alzado(f, l, rng, cara, {"crujia": 3.9, "vano": 1.9, "antepecho": 0.9, "dintel": 2.7,
					"hoja": "corrediza", "repison": 0.07}, Remates.SENCILLA)
	Casco.cierra(f, l, rng)


## Casona: portón al centro o cargado a un lado, ventanas altas con reja o balcón,
## pilastras de cantera en los extremos y cornisa clásica.
static func _casona(f: F, l: Dictionary, rng: RandomNumberGenerator, cara: Array) -> void:
	var e: Dictionary = l["e"]
	var ancho: float = cara[1]
	var n := maxi(2, roundi(ancho / (4.1 * (l["holgura"] if cara[2] else 2.0))))
	var crujia := ancho / n
	var entrada := rng.randi() % n if cara[2] else -1
	var huecos := []
	for i in n:
		var medio := 0.95 if i == entrada else 0.62
		var x := (i + 0.5) * crujia
		huecos.append([x - medio, x + medio, "porton" if i == entrada else "reja"])
	Vanos.planta(f, e, rng, ancho, 0.0, l["pb"], 3.35, huecos)
	for v: Array in huecos:
		if cara[2] and (l["avenida"] or v[2] == "porton"):
			Fachada.enmarca(f, e["adorno"], v[0], v[1], 0.0 if v[2] == "porton" else 0.7, 3.35)
	Casco.alzado(f, l, rng, cara, {"crujia": 4.1, "vano": 1.24, "antepecho": 0.3, "dintel": 3.15,
		"hoja": "alta", "repison": 0.1}, Remates.CLASICA)
	var tope: float = l["h"] - 0.95
	if l["niveles"] > 1:
		Remates.cornisa(f, e["adorno"], ancho, l["pb"] - 0.12, Remates.CORDON, cara[3], cara[4])
		if cara[2]:
			var x := (entrada + 0.5) * crujia
			Remates.balcon(f, x - 1.25, x + 1.25, l["pb"] + 0.3)
	for x: float in [0.36, ancho - 0.36]:
		if cara[2]:
			Fachada.pilastra(f, e["adorno"], x, 0.0, tope)
