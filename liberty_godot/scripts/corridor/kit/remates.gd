extends RefCounted
## Lo que corona o cuelga de una fachada: cornisas, azotea con pretil, marquesinas,
## toldos, balcones, escaleras de incendios y los trastos de azotea. Mismo marco local
## que kit/caras.gd salvo los trastos, que se colocan por su centro.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const HIERRO := Color(0.09, 0.09, 0.095)

## Perfiles (vuelo, altura) que se corren con Caras.moldura.
const CLASICA: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.09, 0.08), Vector2(0.11, 0.3),
	Vector2(0.38, 0.46), Vector2(0.42, 0.66), Vector2(0.0, 0.7)]
const SENCILLA: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.16, 0.1), Vector2(0.18, 0.34), Vector2(0.0, 0.36)]
const TEXANA: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.14, 0.05), Vector2(0.18, 0.55),
	Vector2(0.55, 0.78), Vector2(0.6, 1.05), Vector2(0.0, 1.1)]
const CORDON: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.09, 0.03), Vector2(0.09, 0.2), Vector2(0.0, 0.22)]


static func cornisa(f: F, m: Array, ancho: float, y: float, perfil: Array[Vector2], izq := 0.0, der := 0.0) -> void:
	C.pinta(f, m)
	f.ambient(0.72, 0.95)
	C.moldura(f, ancho, y, PackedVector2Array(perfil), izq, der)


## Ménsulas bajo la cornisa, repartidas a lo ancho.
static func mensulas(f: F, m: Array, ancho: float, y: float, n: int, vuelo := 0.34, alto := 0.55) -> void:
	C.pinta(f, m)
	f.ambient(0.6, 0.85)
	for i in n:
		var x := (i + 0.5) * ancho / n
		f.quad(Vector3(x - 0.11, y, 0.02), Vector3(x + 0.11, y, 0.02),
			Vector3(x + 0.11, y + alto, vuelo), Vector3(x - 0.11, y + alto, vuelo))
		f.tri(Vector3(x - 0.11, y + alto, 0.0), Vector3(x - 0.11, y, 0.02), Vector3(x - 0.11, y + alto, vuelo))
		f.tri(Vector3(x + 0.11, y, 0.02), Vector3(x + 0.11, y + alto, 0.0), Vector3(x + 0.11, y + alto, vuelo))


## Azotea hundida tras el pretil. `piso` es el firme y `tope` la corona del muro. Solo el
## pretil de la calle tiene grueso: los otros van contra el vecino o hacia el patio.
static func azotea(f: F, m: Array, ancho: float, fondo: float, piso: float, tope: float, firme := F.Layer.CONCRETE) -> void:
	var g := 0.25
	f.paint(firme, Color(0.62, 0.6, 0.56))
	f.ambient(0.85, 0.85)
	C.encima(f, 0.0, ancho, piso, -fondo, -g)
	C.pinta(f, m)
	f.ambient(0.6, 0.95)
	C.pano(f, 0.0, ancho, piso, tope, -fondo)
	C.canto_der(f, 0.0, piso, tope, -fondo, -g)
	C.canto_izq(f, ancho, piso, tope, -fondo, -g)
	f.quad(Vector3(ancho, piso, -g), Vector3(0.0, piso, -g), Vector3(0.0, tope, -g), Vector3(ancho, tope, -g))
	f.ambient(1.0, 1.0)
	C.encima(f, 0.0, ancho, tope, -g, 0.0)


## Marquesina volada de concreto con faldón de color y filo de neón opcional.
static func marquesina(f: F, faldon: Array, x0: float, x1: float, y: float, vuelo: float, neon := Color.BLACK) -> void:
	f.paint(F.Layer.CONCRETE, Color(0.72, 0.7, 0.66))
	f.ambient(0.5, 0.95)
	C.debajo(f, x0, x1, y, 0.0, vuelo)
	C.encima(f, x0, x1, y + 0.45, 0.0, vuelo)
	C.pinta(f, faldon)
	f.ambient(0.9, 1.0)
	C.saliente(f, x0, x1, y, y + 0.45, 0.0, vuelo, "lr")
	if neon != Color.BLACK:
		f.paint(F.Layer.SMOOTH, neon, F.Mode.NEON, 0, 40)
		C.saliente(f, x0, x1, y + 0.02, y + 0.07, vuelo, vuelo + 0.04, "tb")


## Toldo de lona inclinado con bambalina.
static func toldo(f: F, color: Color, x0: float, x1: float, y: float, vuelo := 1.3) -> void:
	f.paint(F.Layer.SMOOTH, color)
	f.ambient(0.95, 0.85)
	var a := Vector3(x0, y - 0.55, vuelo)
	var b := Vector3(x1, y - 0.55, vuelo)
	var c := Vector3(x1, y + 0.1, 0.02)
	var d := Vector3(x0, y + 0.1, 0.02)
	f.quad(a, b, c, d)
	f.ambient(0.45, 0.4)
	f.quad(b, a, d, c)
	f.ambient(0.95, 0.95)
	C.pano(f, x0, x1, y - 0.8, y - 0.55, vuelo)
	f.tri(Vector3(x0, y - 0.55, 0.02), a, d)
	f.tri(b, Vector3(x1, y - 0.55, 0.02), c)


## Balcón de losa con herrería: barandal, barrotes al frente y costados.
static func balcon(f: F, x0: float, x1: float, y: float, vuelo := 0.8) -> void:
	f.paint(F.Layer.ASHLAR, Color(0.95, 0.88, 0.8))
	f.ambient(0.6, 0.95)
	C.saliente(f, x0, x1, y - 0.16, y, 0.0, vuelo, "tb")
	f.paint(F.Layer.SMOOTH, HIERRO, F.Mode.METAL, 60, 140)
	f.ambient(0.9, 1.0)
	C.saliente(f, x0, x1, y + 0.95, y + 1.01, 0.0, vuelo - 0.03, "lr")
	var n := maxi(5, roundi((x1 - x0) / 0.3))
	for i in n + 1:
		var x := lerpf(x0, x1 - 0.025, float(i) / n)
		C.pano(f, x, x + 0.025, y, y + 0.96, vuelo - 0.04)
	C.canto_izq(f, x0, y, y + 0.96, vuelo * 0.45, vuelo * 0.45 + 0.03)
	C.canto_der(f, x1, y, y + 0.96, vuelo * 0.45, vuelo * 0.45 + 0.03)


## Escalera de incendios texana: una plataforma con barandal por piso y su tiro.
static func escalera_incendios(f: F, x0: float, y0: float, pisos: int, alto: float) -> void:
	var x1 := x0 + 4.2
	for k in pisos:
		var y := y0 + k * alto
		f.paint(F.Layer.SMOOTH, HIERRO, F.Mode.METAL, 90, 150)
		f.ambient(0.7, 0.95)
		C.saliente(f, x0, x1, y - 0.08, y, 0.0, 1.05, "tb")
		C.saliente(f, x0, x1, y + 0.97, y + 1.03, 0.0, 1.03, "lr")
		for i in 5:
			var x := lerpf(x0, x1 - 0.035, i / 4.0)
			C.pano(f, x, x + 0.035, y, y + 1.0, 1.03)
		_tiro(f, x0 + 0.5, x1 - 0.5, y, alto if k < pisos - 1 else 0.0, k % 2 == 1)


static func _tiro(f: F, x0: float, x1: float, y: float, sube: float, zurdo: bool) -> void:
	if sube == 0.0:
		return
	var a := Vector3(x1 if zurdo else x0, y, 0.62)
	var b := Vector3(x0 if zurdo else x1, y + sube, 0.62)
	C.barra(f, a, b, 0.1)
	for i in range(1, 7):
		var p := a.lerp(b, i / 7.0)
		C.encima(f, p.x - 0.14, p.x + 0.14, p.y, 0.12, 0.62)


## Tinaco de azotea: el cilindro acanalado beige o negro de toda azotea mexicana.
static func tinaco(f: F, p: Vector3, negro: bool) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.09, 0.09, 0.1) if negro else Color(0.78, 0.7, 0.55))
	f.ambient(0.6, 1.0)
	f.lathe(p, PackedVector2Array([Vector2(0.56, 0.0), Vector2(0.58, 1.1), Vector2(0.0, 1.45)]), 7)


## Aire lavado de lámina: sin él no hay verano en el desierto.
static func clima(f: F, p: Vector3, lado := 1.0) -> void:
	f.paint(F.Layer.CORRUGATED, Color(0.72, 0.68, 0.58))
	f.ambient(0.55, 1.0)
	f.box(p + Vector3(0.0, 0.5 * lado, 0.0), Vector3(1.1, lado, 1.1) * Vector3(lado, 1.0, lado))


static func antena(f: F, p: Vector3, alto := 5.0) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.4, 0.4, 0.42), F.Mode.METAL, 180, 120)
	f.ambient(0.9, 1.0)
	C.barra(f, p, p + Vector3(0.0, alto, 0.0), 0.05)
	for y: float in [0.94, 0.76]:
		var medio := 0.45 + (0.94 - y)
		C.barra(f, p + Vector3(-medio, alto * y, 0.0), p + Vector3(medio, alto * y, 0.0), 0.03)


## Anuncio espectacular de azotea con estructura a la vista. Devuelve nada: el texto lo
## pone lots/rotulos.gd sobre la cara, a `z` + 0.2.
static func anuncio(f: F, x0: float, x1: float, y: float, z: float, alto: float, m: Array) -> void:
	f.paint(F.Layer.SMOOTH, HIERRO, F.Mode.METAL, 90, 150)
	f.ambient(0.7, 0.95)
	for i in 4:
		var x := lerpf(x0 + 0.4, x1 - 0.4, i / 3.0)
		C.barra(f, Vector3(x, y, z), Vector3(x, y + 1.6 + alto * 0.5, z), 0.13)
		C.barra(f, Vector3(x, y, z - 2.2), Vector3(x, y + 1.6 + alto * 0.7, z), 0.1)
	C.pinta(f, m)
	f.ambient(0.95, 1.0)
	f.box(Vector3((x0 + x1) * 0.5, y + 1.6 + alto * 0.5, z + 0.1), Vector3(x1 - x0, alto, 0.2), "")
