extends RefCounted
## Lo común a todo edificio de lote: qué caras dan a la calle, medianeras, trasera con
## pocas ventanas, azotea con pretil y sus trastos. Cada familia solo diseña su fachada.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")
const PRETIL := 0.8


static func dado(l: Dictionary) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = l["semilla"]
	return rng


## Caras a la calle: [marco, ancho, es_principal, inglete_izq, inglete_der].
static func calles(l: Dictionary) -> Array[Array]:
	var izq := 1.0 if l["esq_izq"] else 0.0
	var der := 1.0 if l["esq_der"] else 0.0
	var out: Array[Array] = [[l["xf"], l["ancho"], true, izq, der]]
	if l["esq_izq"]:
		out.append([C.cara(l["xf"], l["ancho"], l["fondo"], C.IZQUIERDA), l["fondo"], false, 0.0, 1.0])
	if l["esq_der"]:
		out.append([C.cara(l["xf"], l["ancho"], l["fondo"], C.DERECHA), l["fondo"], false, 1.0, 0.0])
	return out


## El mismo edificio corrido `retiro` metros hacia adentro del predio.
## Con `flanco` queda además suelto de sus vecinos (casas).
static func retira(l: Dictionary) -> Dictionary:
	var r: float = l.get("retiro", 0.0)
	var casa := l.duplicate()
	if r <= 0.0:
		return casa
	casa["xf"] = (l["xf"] as Transform3D).translated_local(Vector3(0.0, 0.0, -r))
	casa["fondo"] = l["fondo"] - r
	for v: StringName in [&"vec_izq", &"vec_der"]:
		casa[v] = [l[v][0], maxf(l[v][1] - r, 0.0)]
	var g: float = l.get("flanco", 0.0)
	if g > 0.0:
		casa.merge({"xf": (casa["xf"] as Transform3D).translated_local(Vector3(g, 0.0, 0.0)), "ancho": l["ancho"] - 2.0 * g,
			"esq_izq": false, "esq_der": false, "vec_izq": [0.0, 1.0], "vec_der": [0.0, 1.0]}, true)
	return casa


## Medianeras, trasera y azotea. Llamar con el estilo ya decidido.
static func cierra(f: F, l: Dictionary, rng: RandomNumberGenerator, trastos := true) -> void:
	var e: Dictionary = l["e"]
	var h: float = l["h"]
	if not l["esq_izq"]:
		_medianera(f, l, rng, C.IZQUIERDA, l["vec_izq"])
	if not l["esq_der"]:
		_medianera(f, l, rng, C.DERECHA, l["vec_der"])
	f.xf = C.cara(l["xf"], l["ancho"], l["fondo"], C.ATRAS)
	C.pinta(f, e["ciego"])
	f.ambient(0.55, 1.0)
	C.pano(f, 0.0, l["ancho"], 0.0, h, 0.0)
	if not (l["esq_izq"] or l["esq_der"]):
		_ventanas_ciegas(f, l, rng, l["ancho"], 2)
	f.xf = l["xf"]
	Remates.azotea(f, e["ciego"], l["ancho"], l["fondo"], h - PRETIL, h)
	if trastos:
		_trastos(f, l, rng)
	f.xf = Transform3D.IDENTITY


## Solo la parte que asoma sobre el vecino o detrás de él.
static func _medianera(f: F, l: Dictionary, rng: RandomNumberGenerator, lado: int, vecino: Array) -> void:
	var h: float = l["h"]
	var fondo: float = l["fondo"]
	var tapa: bool = vecino[0] >= h - 0.05
	if tapa and vecino[1] >= fondo - 0.05:
		return
	f.xf = C.cara(l["xf"], l["ancho"], fondo, lado)
	C.pinta(f, l["e"]["ciego"])
	f.ambient(0.55, 1.0)
	var x0 := 0.0
	var x1 := fondo
	if tapa:
		x0 = vecino[1] if lado == C.DERECHA else 0.0
		x1 = fondo if lado == C.DERECHA else fondo - vecino[1]
	C.pano(f, x0, x1, 0.0, h, 0.0)
	# Junto a un estacionamiento el muro queda a la vista: dos ventanas sueltas por piso.
	# Sin vecino (fondo 0) la pared da contra la tira de la otra calle y no se ve.
	if vecino[0] < l["pb"] and vecino[1] > 0.0:
		for i in 2:
			_ventanas_ciegas(f, l, rng, fondo * 0.5, 6)
			f.xf = f.xf.translated_local(Vector3(fondo * 0.5, 0.0, 0.0))


static func _ventanas_ciegas(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, pisos: int) -> void:
	var e: Dictionary = l["e"]
	for k in mini(l["niveles"] - 1, pisos):
		var y: float = (l["pb"] + k * l["alto"]) + 1.0
		var x: float = rng.randf_range(1.0, ancho - 3.0)
		C.pinta(f, e["marco"])
		f.ambient(0.9, 0.7)
		C.pano(f, x, x + 1.5, y, y + 1.2, 0.02)
		Vanos.vidrio(f, e, 9, rng.randf() < 0.15, x + 0.08, x + 1.42, y + 0.08, y + 1.12, 0.035)


static func _trastos(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var y: float = l["h"] - PRETIL
	var x: float = rng.randf_range(1.6, l["ancho"] - 1.6)
	var z: float = -rng.randf_range(4.0, l["fondo"] - 3.0)
	var texano: bool = l["sector"] == 3
	if rng.randf() < 0.4:
		Remates.clima(f, Vector3(x, y, z), rng.randf_range(0.9, 1.6))
	if not texano and rng.randf() < 0.4:
		Remates.tinaco(f, Vector3(l["ancho"] - x, y, z - 1.5), rng.randf() < 0.45)
	if rng.randf() < 0.07:
		Remates.antena(f, Vector3(x, y, z + 2.0), rng.randf_range(3.5, 6.0))


## Pisos altos, paño de coronación y cornisa de una cara a la calle, sobre la planta baja
## ya dibujada. `p` son los parámetros de la trama más `crujia` (ancho que se busca).
static func alzado(f: F, l: Dictionary, rng: RandomNumberGenerator, cara: Array, p: Dictionary, perfil: Array[Vector2]) -> void:
	var e: Dictionary = l["e"]
	var ancho: float = cara[1]
	var pisos: int = l["niveles"] - 1
	var techo: float = l["pb"] + pisos * l["alto"]
	if pisos > 0:
		var q := p.duplicate()
		q["n"] = maxi(1, roundi(ancho / (p["crujia"] * (l["holgura"] if cara[2] else 2.0))))
		q["vano"] = minf(p["vano"], ancho / q["n"] - 0.7)
		if not cara[2]:
			q["repison"] = 0.0
		if l["alto"] == Fachada.PISO:
			q["antepecho"] = p["antepecho"] + 0.1
			Fachada.columnas(f, e, rng, ancho, l["pb"], pisos, q)
		else:
			Vanos.trama(f, e, rng, ancho, l["pb"], pisos, l["alto"], q)
	C.pinta(f, e["muro"])
	f.ambient(0.9, 1.0)
	C.pano(f, 0.0, ancho, techo, l["h"], 0.0)
	Remates.cornisa(f, e["adorno"], ancho, l["h"] - 0.25 - perfil[-1].y, perfil, cara[3], cara[4])
