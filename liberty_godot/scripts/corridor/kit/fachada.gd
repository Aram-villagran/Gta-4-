extends RefCounted
## Estilo de un edificio (materiales y colores) y piezas que visten el paño entre vanos:
## pilastras, guardapolvos, copetes, bardas y la retícula de columnas de los edificios
## altos. Los vanos están en kit/vanos.gd y los remates en kit/remates.gd.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")
## El sorteo de luz del sombreador cambia cada 3 m de altura mundial: la retícula de
## columnas usa ese mismo piso para que ninguna ventana salga partida.
const PISO := 3.0


## Diccionario de estilo que leen Vanos, Casco y las familias. `opc` pisa lo que haga falta.
static func estilo(muro: Array, adorno: Array, marco: Color, puerta: Color, opc := {}) -> Dictionary:
	var gris := (muro[1] as Color).lerp(Color(0.66, 0.62, 0.56), 0.45)
	var e := {
		"muro": muro, "base": muro, "adorno": adorno, "marco": [F.Layer.SMOOTH, marco],
		"puerta": [F.Layer.SMOOTH, puerta], "zocalo": [adorno[0], (adorno[1] as Color).darkened(0.25)],
		"ciego": [muro[0], gris], "vidrio": Color(0.5, 0.62, 0.68), "luz": 0.22,
	}
	e.merge(opc, true)
	return e


## Pilastra con basa y capitel, de `x` al eje.
static func pilastra(f: F, m: Array, x: float, y0: float, y1: float, ancho := 0.6, vuelo := 0.12) -> void:
	var a := ancho * 0.5
	C.pinta(f, m)
	f.ambient(0.7, 1.0)
	C.saliente(f, x - a, x + a, y0 + 0.5, y1 - 0.32, 0.0, vuelo, "lr")
	C.saliente(f, x - a - 0.05, x + a + 0.05, y0, y0 + 0.55, 0.0, vuelo + 0.06, "t")
	C.saliente(f, x - a - 0.06, x + a + 0.06, y1 - 0.34, y1, 0.0, vuelo + 0.08, "b")


## Enmarcamiento de cantera: jambas y dintel que salen del paño.
static func enmarca(f: F, m: Array, x0: float, x1: float, y0: float, y1: float, g := 0.2, z := 0.06) -> void:
	C.pinta(f, m)
	f.ambient(0.8, 1.0)
	C.pano(f, x0 - g, x0, y0, y1, z)
	C.pano(f, x1, x1 + g, y0, y1, z)
	C.saliente(f, x0 - g - 0.08, x1 + g + 0.08, y1, y1 + 0.3, 0.0, z + 0.05, "b")


## Copete: el pretil sube al centro en escalones para dar cara al letrero o a la fecha.
static func copete(f: F, m: Array, x: float, medio: float, y: float, alto: float) -> void:
	C.pinta(f, m)
	f.ambient(0.85, 1.0)
	f.box(Vector3(x, y + alto * 0.3, -0.13), Vector3(medio * 2.0, alto * 0.6, 0.3))
	f.box(Vector3(x, y + alto * 0.8, -0.13), Vector3(medio * 1.1, alto * 0.4, 0.3))


## Barda de block con castillos y cerramiento, de `x0` a `x1`, con el frente en z = 0.
static func barda(f: F, m: Array, x0: float, x1: float, alto: float) -> void:
	C.pinta(f, m)
	f.ambient(0.55, 1.0)
	C.pano(f, x0, x1, 0.0, alto, 0.0)
	f.quad(Vector3(x1, 0.0, -0.2), Vector3(x0, 0.0, -0.2), Vector3(x0, alto, -0.2), Vector3(x1, alto, -0.2))
	f.paint(F.Layer.CONCRETE, Color(0.75, 0.72, 0.68))
	C.saliente(f, x0, x1, alto - 0.18, alto, -0.23, 0.03, "t")
	var n := maxi(1, roundi((x1 - x0) / 5.0))
	for i in n + 1:
		var x := lerpf(x0, x1 - 0.22, float(i) / n)
		C.saliente(f, x, x + 0.22, 0.0, alto - 0.18, 0.0, 0.03, "lr")


## Retícula para edificios altos: machones de piso a corona, un vidrio por columna y una
## faja de antepecho por piso. Cuesta lo mismo con diez crujías que con tres.
## `p`: n, vano, antepecho (alto de la faja), riel (guillotina), salida (de la faja).
static func columnas(f: F, e: Dictionary, rng: RandomNumberGenerator, ancho: float, y0: float, pisos: int, p: Dictionary) -> void:
	var n: int = p["n"]
	var crujia := ancho / n
	var medio: float = (crujia - p["vano"]) * 0.5
	var y1 := y0 + pisos * PISO
	C.pinta(f, e["muro"])
	f.ambient(0.86, 1.0)
	for i in n + 1:
		Vanos.machon(f, maxf(i * crujia - medio, 0.0), minf(i * crujia + medio, ancho), y0, y1, i > 0, i < n)
	for i in n:
		f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, rng.randi() & 255, int(e["luz"] * 255.0))
		f.ambient(0.85, 0.85)
		C.pano(f, i * crujia + medio, (i + 1) * crujia - medio, y0, y1, -Vanos.HUNDIDO)
	for k in pisos:
		_faja(f, e, medio, ancho - medio, y0 + k * PISO, p)
	C.pinta(f, e["muro"])
	f.ambient(0.45, 0.45)
	C.debajo(f, medio, ancho - medio, y1, -Vanos.HUNDIDO, 0.0)


static func _faja(f: F, e: Dictionary, x0: float, x1: float, y: float, p: Dictionary) -> void:
	var tope: float = y + p["antepecho"]
	var z: float = p.get("salida", -0.04)
	C.pinta(f, e.get("antepecho", e["muro"]))
	f.ambient(0.8, 0.98)
	C.pano(f, x0, x1, y, tope, z)
	f.ambient(0.4, 0.4)
	C.debajo(f, x0, x1, y, -Vanos.HUNDIDO, z)
	C.pinta(f, e["adorno"])
	f.ambient(0.8, 0.95)
	C.encima(f, x0, x1, tope, -Vanos.HUNDIDO, z)
	if p.get("riel", false):
		C.pinta(f, e["marco"])
		C.pano(f, x0, x1, (tope + y + PISO) * 0.5 - 0.035, (tope + y + PISO) * 0.5 + 0.035, -Vanos.HUNDIDO + 0.03)
