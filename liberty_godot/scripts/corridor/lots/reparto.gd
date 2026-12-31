extends RefCounted
## Reparte una manzana en predios: los lados que dan a la calle se parten en frentes
## de 9 a 30 m, las esquinas pertenecen a los lados poniente y oriente, y el centro queda
## de patio. Todo sale de la semilla de la manzana: malla cercana, malla media y cajas de
## colisión leen exactamente los mismos predios.
##
## Un predio es un Dictionary: xf (esquina izquierda del frente, +z a la calle), ancho,
## predio (fondo del terreno), fondo (del edificio), esq_izq y esq_der (cara lateral a la
## calle), vec_izq y vec_der ([altura, fondo] del vecino), semilla, sector, orilla y lo que
## le ponga su familia: tipo, niveles, pb, alto, h (corona del pretil), e (estilo).

const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Chihuahua := preload("res://scripts/corridor/lots/chih_barrios.gd")
const Juarez := preload("res://scripts/corridor/lots/juarez.gd")
const ElPaso := preload("res://scripts/corridor/lots/el_paso.gd")
const Orilla := preload("res://scripts/corridor/lots/orilla.gd")
const SegundoBarrio := preload("res://scripts/corridor/lots/segundo_barrio.gd")
const Sunset := preload("res://scripts/corridor/lots/sunset.gd")
const PISO := Map.CURB
const FONDO := 30.0
const PATIO := 16.0
## Frente máximo buscado: los predios texanos del centro son más anchos que los mexicanos.
const FRENTE := 22.5
const FRENTE_TEXANO := 36.0
const RETIRO := 8.0
## El Paso: al sur de la primera línea es Segundo Barrio y al norte de la otra, Sunset Heights.
const BARRIO_Z := -5150.0
const SUNSET_Z := -6100.0


static func predios(m: Dictionary) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = m["seed"]
	var out: Array[Dictionary] = []
	var lista := tramos(m)
	for i in lista.size():
		lista[i]["indice"] = i
		_reparte(lista[i], m, rng, out)
	return out


## Rectángulo construible y lados con frente. Hacia la autopista no hay banqueta: ahí el
## lote se retira 8 m y le da la espalda, salvo que no tenga otra calle.
static func terreno(m: Dictionary) -> Array:
	var r: Rect2 = m["lot"]
	var c: Rect2 = m["curb"]
	var s: int = m["sides"]
	if s & Blocks.W and is_equal_approx(r.position.x, c.position.x):
		r = r.grow_individual(-RETIRO, 0.0, 0.0, 0.0)
		s = s if s == Blocks.W else s & ~Blocks.W
	if s & Blocks.E and is_equal_approx(r.end.x, c.end.x):
		r = r.grow_individual(0.0, 0.0, -RETIRO, 0.0)
		s = s if s == Blocks.E else s & ~Blocks.E
	return [r, s]


## Los lados con vialidad como tiras: origen y giro, largo, fondo y si remata en esquina.
static func tramos(m: Dictionary) -> Array[Dictionary]:
	var t := terreno(m)
	var r: Rect2 = t[0]
	var s: int = t[1]
	var px := _fondo(r.size.x, s & Blocks.W, s & Blocks.E)
	var pz := _fondo(r.size.y, s & Blocks.N, s & Blocks.S)
	var x0 := r.position.x + (px if s & Blocks.W else 0.0)
	var x1 := r.end.x - (px if s & Blocks.E else 0.0)
	var out: Array[Dictionary] = []
	if s & Blocks.W:
		out.append(_tira(-PI * 0.5, r.position.x, r.position.y, r.size.y, px, s & Blocks.N, s & Blocks.S))
	if s & Blocks.E:
		out.append(_tira(PI * 0.5, r.end.x, r.end.y, r.size.y, px, s & Blocks.S, s & Blocks.N))
	if s & Blocks.S and x1 - x0 >= 9.0:
		out.append(_tira(0.0, x0, r.end.y, x1 - x0, pz, 0, 0))
	if s & Blocks.N and x1 - x0 >= 9.0:
		out.append(_tira(PI, x1, r.position.y, x1 - x0, pz, 0, 0))
	return out


## Hueco central de la manzana, ya sin las tiras construidas.
static func patio(m: Dictionary) -> Rect2:
	var t := terreno(m)
	var r: Rect2 = t[0]
	var s: int = t[1]
	var px := _fondo(r.size.x, s & Blocks.W, s & Blocks.E)
	var pz := _fondo(r.size.y, s & Blocks.N, s & Blocks.S)
	return r.grow_individual(-px if s & Blocks.W else 0.0, -pz if s & Blocks.N else 0.0,
		-px if s & Blocks.E else 0.0, -pz if s & Blocks.S else 0.0)


## Manzana de las columnas o filas de fuera: ahí termina la ciudad.
static func es_orilla(m: Dictionary) -> bool:
	var curb: Rect2 = m["curb"]
	for region: Rect2 in Blocks.REGIONS:
		if region.encloses(curb):
			return not region.grow(-12.0).encloses(curb)
	return false


static func _fondo(total: float, a: int, b: int) -> float:
	return minf(FONDO, (total - PATIO) * 0.5) if a and b else minf(FONDO, total - 2.0)


static func _tira(yaw: float, x: float, z: float, largo: float, fondo: float, izq: int, der: int) -> Dictionary:
	return {"xf": Transform3D(Basis(Vector3.UP, yaw), Vector3(x, PISO, z)), "largo": largo,
		"fondo": fondo, "esq_izq": izq != 0, "esq_der": der != 0}


static func _reparte(tramo: Dictionary, m: Dictionary, rng: RandomNumberGenerator, out: Array[Dictionary]) -> void:
	var buscado := FRENTE
	if m["sector"] == Map.Sector.CHIHUAHUA:
		buscado = Chihuahua.frente(tramo["xf"].origin)
	elif m["sector"] == Map.Sector.EL_PASO:
		var z: float = (tramo["xf"] as Transform3D).origin.z
		buscado = 26.0 if z > BARRIO_Z else (24.5 if z < SUNSET_Z else FRENTE_TEXANO)
	var anchos := _anchos(tramo["largo"], buscado, rng)
	var primero := out.size()
	var avenida := _es_avenida(tramo)
	var x := 0.0
	for i in anchos.size():
		var l := {
			"xf": (tramo["xf"] as Transform3D).translated_local(Vector3(x, 0.0, 0.0)),
			"ancho": anchos[i], "predio": tramo["fondo"], "fondo": tramo["fondo"],
			"esq_izq": i == 0 and tramo["esq_izq"], "esq_der": i == anchos.size() - 1 and tramo["esq_der"],
			"vec_izq": [0.0, 0.0], "vec_der": [0.0, 0.0], "sector": m["sector"],
			"semilla": rng.randi(), "orilla": es_orilla(m), "tramo": tramo["indice"], "avenida": avenida, "holgura": (1.0 if avenida else 1.27) * (1.45 if m["sector"] == Map.Sector.EL_PASO else 1.33),
		}
		if not (l["esq_izq"] or l["esq_der"]):
			l["fondo"] = snappedf(tramo["fondo"] * rng.randf_range(0.6, 1.0), 0.1)
		familia(l).planea(l, rng)
		if not l.has("cajas"):
			l["cajas"] = [[0.0, l["ancho"], 0.0, -l["fondo"], l["h"]]]
		x += anchos[i]
		out.append(l)
	for i in range(primero, out.size()):
		if i > primero:
			out[i]["vec_izq"] = [out[i - 1].get("tapa", out[i - 1]["h"]), out[i - 1]["fondo"]]
		if i < out.size() - 1:
			out[i]["vec_der"] = [out[i + 1].get("tapa", out[i + 1]["h"]), out[i + 1]["fondo"]]


## Los frentes de avenida llevan más rótulos y vanos más apretados. En las calles de
## atrás la `holgura` abre la crujía: menos ventanas y más muro.
static func _es_avenida(tramo: Dictionary) -> bool:
	var p: Vector3 = tramo["xf"] * Vector3(tramo["largo"] * 0.5, 0.0, 10.0)
	for road: Array in Map.ROADS:
		if road[4] == Map.Road.AVENIDA and Map.road_rect(road, 4.0).has_point(Vector2(p.x, p.z)):
			return true
	return false


static func familia(l: Dictionary) -> GDScript:
	if l["sector"] == Map.Sector.EL_PASO:
		var z: float = (l["xf"] as Transform3D).origin.z
		return SegundoBarrio if z > BARRIO_Z else (Sunset if z < SUNSET_Z else ElPaso)
	if l["orilla"] and l["sector"] != Map.Sector.CHIHUAHUA:
		return Orilla
	match l["sector"]:
		Map.Sector.CHIHUAHUA:
			return Chihuahua
		Map.Sector.JUAREZ:
			return Juarez
	return ElPaso


## Frentes desiguales que suman el largo exacto y rondan el frente pedido.
static func _anchos(largo: float, frente: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := maxi(1, ceili(largo / frente))
	var out := PackedFloat32Array()
	var suma := 0.0
	for i in n:
		out.append(rng.randf_range(0.8, 1.2))
		suma += out[i]
	for i in n:
		out[i] *= largo / suma
	return out
