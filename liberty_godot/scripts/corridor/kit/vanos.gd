extends RefCounted
## Vanos hundidos de verdad: machones al frente, antepechos, reposos y vidrio atrás.
## Un piso comparte antepecho, reposo y plafón entre todos sus vanos, por eso una
## ventana cuesta unos veinte vértices y no cincuenta.
##
## `e` es el estilo del edificio: muro, base, adorno, marco, puerta (materiales de
## Caras.pinta), vidrio (Color) y luz (fracción de ventanas encendidas de noche).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const HUNDIDO := 0.22
const ZOCALO := 0.5
## Ancho de la puerta dentro de un vano "local", que comparte marco con su aparador.
const PUERTA := 1.15


## Reparto de cada hoja: [varas verticales, grueso, alturas relativas de los rieles].
const HOJAS := {
	"fija": [0, 0.06, []], "guillotina": [0, 0.07, [0.5]], "corrediza": [1, 0.07, []],
	"alta": [1, 0.08, [0.76]], "pareada": [1, 0.3, [0.5]], "fabrica": [2, 0.06, [0.36, 0.7]],
}


## Pisos iguales entre `y0` e `y0 + pisos * alto`. `p`: n (vanos), vano (ancho),
## antepecho y dintel (alturas sobre el piso), resalte (cuánto se remete el antepecho
## respecto al machón), repison (vuelo) y hoja (clave de HOJAS). Las varas corren por
## detrás de los antepechos y los rieles por detrás de los machones: una tira sirve a
## toda la columna o a todo el piso.
static func trama(f: F, e: Dictionary, rng: RandomNumberGenerator, ancho: float, y0: float, pisos: int, alto: float, p: Dictionary) -> void:
	var n: int = p["n"]
	var crujia := ancho / n
	var medio: float = (crujia - p["vano"]) * 0.5
	var y1 := y0 + pisos * alto
	var remetido: float = p.get("resalte", 0.03)
	C.pinta(f, e["muro"])
	f.ambient(0.86, 1.0)
	for i in n + 1:
		machon(f, maxf(i * crujia - medio, 0.0), minf(i * crujia + medio, ancho), y0, y1, i > 0, i < n)
	var previo := y0
	for k in pisos + 1:
		var base := y0 + k * alto
		# El último paño sube por detrás de la coronación: si no, desde la banqueta se ve
		# el cielo por la rendija del resalte.
		var tope: float = base + p["antepecho"] if k < pisos else y1 + 0.6
		C.pinta(f, e.get("antepecho", e["muro"]))
		f.ambient(0.82, 0.96)
		C.pano(f, medio, ancho - medio, previo, tope, -remetido)
		if k < pisos:
			previo = base + p["dintel"]
			_piso(f, e, rng, crujia, medio, base, p)
	_varas(f, e, p, crujia, medio, y0 + p["antepecho"], previo)


static func _varas(f: F, e: Dictionary, p: Dictionary, crujia: float, medio: float, y0: float, y1: float) -> void:
	var h: Array = HOJAS[p["hoja"]]
	var vano: float = p["vano"]
	C.pinta(f, e["marco"])
	f.ambient(0.7, 0.7)
	C.pano(f, medio, crujia * p["n"] - medio, y0, y1, -HUNDIDO)
	C.pinta(f, e["adorno"] if h[1] > 0.2 else e["marco"])
	f.ambient(0.8, 0.8)
	for i: int in p["n"]:
		for j in range(1, h[0] + 1):
			var x: float = i * crujia + medio + vano * j / (h[0] + 1.0)
			C.pano(f, x - h[1] * 0.5, x + h[1] * 0.5, y0, y1, -HUNDIDO + 0.05)


static func _piso(f: F, e: Dictionary, rng: RandomNumberGenerator, crujia: float, medio: float, base: float, p: Dictionary) -> void:
	var x0 := medio
	var x1: float = crujia * p["n"] - medio
	var y0: float = base + p["antepecho"]
	var y1: float = base + p["dintel"]
	# Sin tapa por arriba: un repisón a cuatro metros solo enseña el canto y el envés.
	C.pinta(f, e["adorno"])
	f.ambient(0.75, 0.9)
	var vuelo: float = p.get("repison", 0.0)
	if vuelo > 0.0:
		C.saliente(f, x0, x1, y0 - 0.14, y0, -0.05, vuelo, "b")
	f.ambient(0.5, 0.5)
	C.debajo(f, x0, x1, y1, -HUNDIDO, 0.0)
	C.pinta(f, e["marco"])
	f.ambient(0.7, 0.55)
	for r: float in HOJAS[p["hoja"]][2]:
		var y := lerpf(y0, y1, r)
		C.pano(f, x0, x1, y - 0.035, y + 0.035, -HUNDIDO + 0.04)
	for i: int in p["n"]:
		luna(f, e, rng, i * crujia + medio + 0.07, (i + 1) * crujia - medio - 0.07, y0 + 0.07, y1 - 0.07)


## Machón: paño al frente y jambas hundidas hacia los vanos que tenga a cada lado.
static func machon(f: F, x0: float, x1: float, y0: float, y1: float, vano_izq: bool, vano_der: bool, z := 0.0) -> void:
	C.pano(f, x0, x1, y0, y1, z)
	if vano_izq:
		C.canto_izq(f, x0, y0, y1, z - HUNDIDO, z)
	if vano_der:
		C.canto_der(f, x1, y0, y1, z - HUNDIDO, z)


## Vidrio. La lotería de encendido se decide aquí y no en el shader, que la echa por
## franjas de 3 m de altura mundial y partiría en dos una ventana.
static func vidrio(f: F, e: Dictionary, semilla: int, lit: bool, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, semilla, 255 if lit else 0)
	f.ambient(0.95, 0.6)
	C.pano(f, x0, x1, y0, y1, z)


## Un vidrio con su suerte de luz y, a veces, persiana. De noche los aparadores ganan a
## los pisos altos, que es lo que ilumina la banqueta sin pasar del cuarto del total.
static func luna(f: F, e: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float) -> void:
	vidrio(f, e, rng.randi() & 255, rng.randf() < e["luz"] * 0.75, x0, x1, y0, y1, -HUNDIDO + 0.012)
	if rng.randf() < 0.1:
		_persiana(f, rng, x0, x1, y0, y1, -HUNDIDO + 0.03)


## Persiana o cortina a media altura: rompe la repetición de vidrios iguales.
static func _persiana(f: F, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.72, 0.68, 0.58).darkened(rng.randf() * 0.35))
	f.ambient(0.8, 0.5)
	C.pano(f, x0, x1, lerpf(y0, y1, rng.randf_range(0.35, 0.75)), y1 - 0.07, z)


## Planta baja. `vanos` = [[x0, x1, tipo], ...] de izquierda a derecha con tipos de
## `_relleno`. Marco, travesaño y zócalo son tiras corridas por detrás o por delante de
## los machones, y el zócalo solo se corta donde se entra.
static func planta(f: F, e: Dictionary, rng: RandomNumberGenerator, ancho: float, y0: float, y1: float, dintel: float, vanos: Array) -> void:
	var previo := 0.0
	C.pinta(f, e["base"])
	f.ambient(0.62, 1.0)
	for i in vanos.size() + 1:
		machon(f, previo, vanos[i][0] if i < vanos.size() else ancho, y0, dintel, i > 0, i < vanos.size())
		if i < vanos.size():
			previo = vanos[i][1]
	f.ambient(0.9, 1.0)
	C.pano(f, 0.0, ancho, dintel, y1, 0.0)
	_zocalo(f, e, ancho, y0, vanos)
	if vanos.is_empty():
		return
	C.pinta(f, e["marco"])
	f.ambient(0.7, 0.5)
	C.pano(f, vanos[0][0], vanos[-1][1], y0, dintel, -HUNDIDO)
	C.pano(f, vanos[0][0], vanos[-1][1], dintel - 0.66, dintel - 0.59, -HUNDIDO + 0.04)
	C.pinta(f, e["base"])
	f.ambient(0.45, 0.45)
	C.debajo(f, vanos[0][0], vanos[-1][1], dintel, -HUNDIDO, 0.0)
	for v: Array in vanos:
		_relleno(f, e, rng, v[0], v[1], y0, dintel, v[2])


static func _zocalo(f: F, e: Dictionary, ancho: float, y0: float, vanos: Array) -> void:
	C.pinta(f, e["zocalo"])
	f.ambient(0.5, 0.9)
	var previo := 0.0
	for i in vanos.size() + 1:
		var tope := ancho
		if i < vanos.size():
			if vanos[i][2] in ["aparador", "reja", "ventana"]:
				continue
			tope = vanos[i][0]
		C.saliente(f, previo, tope, y0, y0 + ZOCALO, -HUNDIDO, 0.025, "t")
		if i < vanos.size():
			previo = vanos[i][0] + PUERTA if vanos[i][2] == "local" else vanos[i][1]


static func _relleno(f: F, e: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, tipo: String) -> void:
	match tipo:
		"local":
			puerta(f, e, rng, x0, x0 + PUERTA, y0, y1)
			aparador(f, e, rng, x0 + PUERTA, x1, y0, y1)
		"aparador":
			aparador(f, e, rng, x0, x1, y0, y1)
		"cortina":
			cortina(f, e, x0, x1, y0, y1)
		"puerta":
			puerta(f, e, rng, x0, x1, y0, y1)
		"porton":
			porton(f, e, x0, x1, y0, y1)
		"cantina":
			cantina(f, e, x0, x1, y0, y1)
		"reja":
			ventana_baja(f, e, rng, x0, x1, y0, y1, true)
		_:
			ventana_baja(f, e, rng, x0, x1, y0, y1, false)


## Aparador de local sobre el zócalo corrido, partido por una vara.
static func aparador(f: F, e: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float) -> void:
	vidrio(f, e, rng.randi() & 255, rng.randf() < e["luz"] * 1.8, x0 + 0.06, x1 - 0.06, y0 + ZOCALO + 0.06, y1 - 0.06, -HUNDIDO + 0.012)
	if x1 - x0 > 2.4:
		var x := lerpf(x0, x1, 0.5 if x1 - x0 < 3.4 else 0.36)
		C.pinta(f, e["marco"])
		C.pano(f, x - 0.035, x + 0.035, y0 + ZOCALO, y1, -HUNDIDO + 0.05)


## Cortina metálica bajada, con su cajón.
static func cortina(f: F, e: Dictionary, x0: float, x1: float, y0: float, y1: float) -> void:
	f.paint(F.Layer.SHUTTER, e.get("cortina", Color(0.7, 0.7, 0.68)))
	f.ambient(0.5, 0.75)
	C.pano(f, x0, x1, y0, y1 - 0.35, -HUNDIDO + 0.05)
	C.pinta(f, e["marco"])
	f.ambient(0.6, 0.7)
	C.saliente(f, x0, x1, y1 - 0.38, y1, -HUNDIDO, -0.05, "b")


## Puerta de una hoja con vidrio y banderola encima del travesaño corrido.
static func puerta(f: F, e: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float) -> void:
	var alto := y1 - 0.66
	C.pinta(f, e["puerta"])
	f.ambient(0.6, 0.8)
	C.pano(f, x0 + 0.07, x1 - 0.07, y0 + 0.02, alto, -HUNDIDO + 0.02)
	var lit: bool = rng.randf() < e["luz"]
	vidrio(f, e, 40, lit, x0 + 0.22, x1 - 0.22, y0 + 1.0, alto - 0.18, -HUNDIDO + 0.035)
	vidrio(f, e, 40, lit, x0 + 0.07, x1 - 0.07, alto + 0.09, y1 - 0.07, -HUNDIDO + 0.02)


## Portón de madera de dos hojas con tableros saltados.
static func porton(f: F, e: Dictionary, x0: float, x1: float, y0: float, y1: float) -> void:
	C.pinta(f, e["puerta"])
	f.ambient(0.45, 0.6)
	C.pano(f, x0, x1, y0, y1, -HUNDIDO + 0.05)
	f.ambient(0.65, 0.9)
	var medio := (x0 + x1) * 0.5
	for lado: Array in [[x0 + 0.12, medio - 0.07], [medio + 0.07, x1 - 0.12]]:
		C.pano(f, lado[0], lado[1], y0 + 0.2, y0 + 1.1, -HUNDIDO + 0.1)
		C.pano(f, lado[0], lado[1], y0 + 1.25, y1 - 0.15, -HUNDIDO + 0.1)


## Cantina: umbral oscuro y puertas batientes a media altura.
static func cantina(f: F, e: Dictionary, x0: float, x1: float, y0: float, y1: float) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.05, 0.035, 0.03))
	f.ambient(0.3, 0.25)
	C.pano(f, x0, x1, y0, y1, -HUNDIDO + 0.05)
	C.pinta(f, e["puerta"])
	f.ambient(0.7, 0.95)
	var medio := (x0 + x1) * 0.5
	for lado: Array in [[x0 + 0.04, medio - 0.02], [medio + 0.02, x1 - 0.04]]:
		C.pano(f, lado[0], lado[1], y0 + 0.45, y0 + 1.65, -0.1)
		C.pano(f, lado[0] + 0.1, lado[1] - 0.1, y0 + 0.6, y0 + 1.5, -0.085)


## Ventana de planta baja con repisón y, en las casonas, reja de solera.
static func ventana_baja(f: F, e: Dictionary, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, reja: bool) -> void:
	var piso := y0 + (0.7 if reja else 1.0)
	C.pinta(f, e["base"])
	f.ambient(0.55, 0.95)
	C.pano(f, x0, x1, y0 + ZOCALO, piso, 0.0)
	C.pinta(f, e["adorno"])
	f.ambient(0.7, 0.95)
	C.saliente(f, x0 - 0.1, x1 + 0.1, piso - 0.12, piso, -HUNDIDO, 0.09, "t")
	luna(f, e, rng, x0 + 0.07, x1 - 0.07, piso + 0.07, y1 - 0.07)
	C.pinta(f, e["marco"])
	C.pano(f, (x0 + x1) * 0.5 - 0.035, (x0 + x1) * 0.5 + 0.035, piso, y1, -HUNDIDO + 0.05)
	if not reja:
		return
	f.paint(F.Layer.SMOOTH, Color(0.07, 0.07, 0.075), F.Mode.METAL, 60, 140)
	f.ambient(0.9, 0.8)
	var n := maxi(4, roundi((x1 - x0) / 0.3))
	for i in range(1, n):
		var x := lerpf(x0, x1, float(i) / n)
		C.pano(f, x - 0.013, x + 0.013, piso, y1, 0.02)
	C.pano(f, x0, x1, y1 - 0.42, y1 - 0.38, 0.025)


## Arco de medio punto con arquivolta e intradós, dentro de un paño de `x0` a `x1`
## que llega hasta `tope`. El hueco es de radio `r` y arranca en `arranque`.
static func arco(f: F, e: Dictionary, x0: float, x1: float, arranque: float, tope: float, r: float, hondo := HUNDIDO, gajos := 8) -> void:
	var eje := (x0 + x1) * 0.5
	for i in gajos:
		var a := PI - PI * i / gajos
		var b := PI - PI * (i + 1) / gajos
		var p := Vector2(eje + cos(a) * r, arranque + sin(a) * r)
		var q := Vector2(eje + cos(b) * r, arranque + sin(b) * r)
		C.pinta(f, e["base"])
		f.ambient(0.85, 1.0)
		f.quad(Vector3(p.x, p.y, 0.0), Vector3(q.x, q.y, 0.0), Vector3(q.x, tope, 0.0), Vector3(p.x, tope, 0.0))
		f.ambient(0.5, 0.5)
		f.quad(Vector3(p.x, p.y, -hondo), Vector3(q.x, q.y, -hondo), Vector3(q.x, q.y, 0.0), Vector3(p.x, p.y, 0.0))
		C.pinta(f, e["adorno"])
		f.ambient(0.85, 1.0)
		var u := Vector2(eje + cos(a) * (r + 0.28), arranque + sin(a) * (r + 0.28))
		var v := Vector2(eje + cos(b) * (r + 0.28), arranque + sin(b) * (r + 0.28))
		f.quad(Vector3(p.x, p.y, 0.05), Vector3(q.x, q.y, 0.05), Vector3(v.x, v.y, 0.05), Vector3(u.x, u.y, 0.05))
	C.pinta(f, e["base"])
	f.ambient(0.85, 1.0)
	C.pano(f, x0, eje - r, arranque, tope, 0.0)
	C.pano(f, eje + r, x1, arranque, tope, 0.0)
