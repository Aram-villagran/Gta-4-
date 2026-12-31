extends RefCounted
## Centro de El Paso: ladrillo texano rojo y café con cornisa volada, ventanas de
## guillotina y escaleras de incendio, bodegas y las torres alrededor de la plaza.

const Baldio := preload("res://scripts/corridor/lots/baldio.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const Comercio := preload("res://scripts/corridor/lots/comercio.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")
const Torre := preload("res://scripts/corridor/lots/torre.gd")

const ROJOS: Array[Color] = [Color(1.0, 0.92, 0.88), Color(0.85, 0.72, 0.66), Color(1.0, 0.8, 0.7)]
const CAFES: Array[Color] = [Color(1.0, 0.94, 0.86), Color(0.82, 0.72, 0.62), Color(0.95, 0.82, 0.66)]
const HERRAJES: Array[Color] = [Color(0.12, 0.22, 0.18), Color(0.16, 0.13, 0.12), Color(0.85, 0.82, 0.74), Color(0.3, 0.12, 0.1)]
const CENTRO := Vector2(0.0, -5500.0)
## Cortez Building y Bassett Tower: piezas dentro de manzana con predios.
const PREDIOS: Array[Rect2] = [Rect2(108.5, -5441.5, 30.0, 42.0), Rect2(208.5, -5591.5, 30.0, 34.0)]


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	var esquina: bool = l["esq_izq"] or l["esq_der"]
	var o := (l["xf"] as Transform3D).origin
	var cerca := CENTRO.distance_to(Vector2(o.x, o.z))
	if _ocupado(l):
		l.merge({"tipo": &"vacio", "niveles": 0, "h": 0.0, "cajas": []})
		return
	var suerte := rng.randf()
	if suerte < (0.52 if esquina else 0.26) and cerca < 240.0:
		Torre.planea(l, rng)
	elif suerte > (0.93 if cerca < 240.0 else 0.87) and not esquina:
		Baldio.planea(l, rng)
	else:
		var alto := rng.randf() < (0.5 if cerca < 300.0 else 0.25)
		ladrillo(l, rng, 4 + rng.randi() % (8 if cerca < 240.0 else 4) if alto else 2 + rng.randi() % 2)


## Edificio de ladrillo de `niveles`. Los de dos o tres a veces son bodega.
static func ladrillo(l: Dictionary, rng: RandomNumberGenerator, niveles: int) -> void:
	var muro := [F.Layer.BRICK_RED, ROJOS[rng.randi() % 3]] if rng.randf() < 0.55 else [F.Layer.BRICK_TAN, CAFES[rng.randi() % 3]]
	var piedra := [F.Layer.ASHLAR, Color(0.98, 0.94, 0.86)]
	if rng.randf() < 0.4:
		piedra = [F.Layer.SMOOTH, HERRAJES[rng.randi() % 4].lightened(0.12)]
	l["e"] = Fachada.estilo(muro, piedra, HERRAJES[rng.randi() % 4], HERRAJES[rng.randi() % 4], {"luz": 0.2})
	l.merge({"tipo": &"ladrillo", "giro": [&"tienda", &"tienda", &"tienda", &"farmacia", &"cantina"][rng.randi() % 5],
		"niveles": niveles, "pb": 4.6, "alto": 3.8, "marquesina": 0.3})
	if niveles > 3:
		l.merge({"pb": 5.85, "alto": Fachada.PISO}, true)
	elif not (l["esq_izq"] or l["esq_der"]) and rng.randf() < 0.2:
		l.merge({"tipo": &"bodega", "pb": 5.0, "alto": 4.2}, true)
	l["h"] = l["pb"] + (l["niveles"] - 1) * l["alto"] + 1.5


## Predios que ya ocupa un edificio emblemático dentro de una manzana corriente.
static func _ocupado(l: Dictionary) -> bool:
	var xf: Transform3D = l["xf"]
	var r := Rect2(xf.origin.x, xf.origin.z, 0.0, 0.0)
	for p: Vector3 in [Vector3(l["ancho"], 0.0, 0.0), Vector3(0.0, 0.0, -l["fondo"]), Vector3(l["ancho"], 0.0, -l["fondo"])]:
		var q := xf * p
		r = r.expand(Vector2(q.x, q.z))
	for predio: Rect2 in PREDIOS:
		if predio.grow(-0.3).intersects(r):
			return true
	return false


static func construye(f: F, l: Dictionary) -> void:
	if l["tipo"] == &"vacio":
		return
	if not l.has("e"):
		Baldio.construye(f, l)
		return
	if l["tipo"] == &"torre":
		Torre.construye(f, l)
		return
	var rng := Casco.dado(l)
	var p := {"crujia": 5.2, "vano": 2.6, "antepecho": 0.85, "dintel": 2.95, "hoja": "pareada", "repison": 0.08, "riel": true}
	if rng.randf() < 0.4 or l["alto"] == Fachada.PISO:
		p.merge({"crujia": 4.2, "vano": 1.5, "hoja": "guillotina"}, true)
	if l["tipo"] == &"bodega":
		p = {"crujia": 4.2, "vano": 2.7, "antepecho": 1.1, "dintel": 3.2, "hoja": "fabrica", "repison": 0.06}
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		if l["tipo"] == &"bodega":
			_anden(f, l, rng, cara)
		else:
			Comercio.planta_baja(f, l, rng, cara)
			Remates.cornisa(f, l["e"]["adorno"], cara[1], l["pb"] - 0.18, Remates.CORDON, cara[3], cara[4])
		Casco.alzado(f, l, rng, cara, p, Remates.TEXANA if l["niveles"] > 1 else Remates.SENCILLA)
		_fierros(f, l, rng, cara)
	Casco.cierra(f, l, rng)
	if l["niveles"] >= 3 and l["semilla"] % 5 < 2:
		f.xf = l["xf"]
		Kit.tanque(f, Vector3(l["ancho"] * 0.62, l["h"] - Casco.PRETIL, -l["fondo"] * 0.55))
		f.xf = Transform3D.IDENTITY


## Bodega: portones de cortina sobre andén y una puerta de servicio.
static func _anden(f: F, l: Dictionary, rng: RandomNumberGenerator, cara: Array) -> void:
	var ancho: float = cara[1]
	var n := maxi(1, floori((ancho - 2.2) / 4.6))
	var huecos := [[0.5, 1.55, "puerta"]]
	for i in n:
		var x := 2.2 + (i + 0.5) * (ancho - 2.2) / n
		huecos.append([x - 1.6, x + 1.6, "cortina"])
	Comercio.Vanos.planta(f, l["e"], rng, ancho, 0.0, l["pb"], 3.6, huecos)
	if cara[2]:
		Rotulos.letras(f, [F.Layer.SMOOTH, Color(0.93, 0.9, 0.82)], ["DRY GOODS", "FREIGHT CO.", "COTTON", "WAREHOUSE"][rng.randi() % 4],
			ancho * 0.5, l["pb"] - 1.05, 0.03, 0.72, ancho - 2.0)


static func _fierros(f: F, l: Dictionary, rng: RandomNumberGenerator, cara: Array) -> void:
	var pisos: int = l["niveles"] - 1
	if pisos < 1 or rng.randf() < (0.75 if cara[2] else 0.3):
		return
	var x := snappedf((cara[1] as float) * rng.randf_range(0.2, 0.6), 0.1)
	Remates.escalera_incendios(f, minf(x, cara[1] - 4.6), l["pb"] + 0.15, mini(pisos, 4), l["alto"])
