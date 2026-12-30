extends RefCounted
## Caras sueltas en el marco local de una fachada: x a la derecha vista desde la calle,
## y arriba, z hacia afuera. Dibujar solo lo visible es lo que permite tener cien
## edificios con vanos hundidos dentro del presupuesto de una celda.

const F := preload("res://scripts/corridor/mesh_forge.gd")
const FRENTE := 0
const DERECHA := 1
const ATRAS := 2
const IZQUIERDA := 3


## Material guardado como [capa, color, modo, a, b], y los tres últimos son opcionales.
static func pinta(f: F, m: Array) -> void:
	if m.size() > 2:
		f.paint(m[0], m[1], m[2], m[3], m[4])
	else:
		f.paint(m[0], m[1])


## Marco de una de las cuatro caras de un volumen de `ancho` por `fondo` cuyo frente es `base`.
static func cara(base: Transform3D, ancho: float, fondo: float, lado: int) -> Transform3D:
	match lado:
		DERECHA:
			return base * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(ancho, 0.0, 0.0))
		ATRAS:
			return base * Transform3D(Basis(Vector3.UP, PI), Vector3(ancho, 0.0, -fondo))
		IZQUIERDA:
			return base * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 0.0, -fondo))
	return base


static func pano(f: F, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	f.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z))


## Canto que mira a +X (jamba izquierda de un vano) y su opuesto.
static func canto_der(f: F, x: float, y0: float, y1: float, z0: float, z1: float) -> void:
	f.quad(Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3(x, y1, z0), Vector3(x, y1, z1))


static func canto_izq(f: F, x: float, y0: float, y1: float, z0: float, z1: float) -> void:
	f.quad(Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3(x, y1, z1), Vector3(x, y1, z0))


static func encima(f: F, x0: float, x1: float, y: float, z0: float, z1: float) -> void:
	f.quad(Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0))


static func debajo(f: F, x0: float, x1: float, y: float, z0: float, z1: float) -> void:
	f.quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1))


## Pieza pegada al muro: frente y las caras pedidas ("t" arriba, "b" abajo, "l" "r" costados).
static func saliente(f: F, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, lados := "tblr") -> void:
	pano(f, x0, x1, y0, y1, z1)
	if lados.contains("t"):
		encima(f, x0, x1, y1, z0, z1)
	if lados.contains("b"):
		debajo(f, x0, x1, y0, z0, z1)
	if lados.contains("l"):
		canto_izq(f, x0, y0, y1, z0, z1)
	if lados.contains("r"):
		canto_der(f, x1, y0, y1, z0, z1)


## Moldura corrida: `perfil` = (vuelo, altura) de abajo arriba. En esquina (`izq`, `der` = 1)
## el extremo se corta a inglete para que las dos calles compartan arista.
static func moldura(f: F, ancho: float, y: float, perfil: PackedVector2Array, izq := 0.0, der := 0.0) -> void:
	for k in perfil.size() - 1:
		var p := perfil[k]
		var q := perfil[k + 1]
		f.quad(Vector3(-p.x * izq, y + p.y, p.x), Vector3(ancho + p.x * der, y + p.y, p.x),
			Vector3(ancho + q.x * der, y + q.y, q.x), Vector3(-q.x * izq, y + q.y, q.x))
	if izq == 0.0:
		_tapa(f, 0.0, y, perfil, true)
	if der == 0.0:
		_tapa(f, ancho, y, perfil, false)


## Tapa del extremo en un solo cuadro: la garganta del perfil no se lee de canto.
static func _tapa(f: F, x: float, y: float, perfil: PackedVector2Array, izquierda: bool) -> void:
	var n := perfil.size()
	var a := Vector3(x, y + perfil[0].y, 0.0)
	var b := Vector3(x, y + perfil[n - 3].y, perfil[n - 3].x)
	var c := Vector3(x, y + perfil[n - 2].y, perfil[n - 2].x)
	var d := Vector3(x, y + perfil[-1].y, 0.0)
	if izquierda:
		f.quad(a, b, c, d)
	else:
		f.quad(b, a, d, c)


## Barra de tres caras: la sección más barata que se ve desde cualquier lado.
static func barra(f: F, a: Vector3, b: Vector3, grueso: float) -> void:
	var eje := (b - a).normalized()
	var u := eje.cross(Vector3.UP if absf(eje.y) < 0.9 else Vector3.RIGHT).normalized() * grueso * 0.58
	var v := eje.cross(u.normalized()) * grueso * 0.58
	var esquinas: Array[Vector3] = [u, -u * 0.5 + v * 0.87, -u * 0.5 - v * 0.87]
	for i in 3:
		var p := esquinas[i]
		var q := esquinas[(i + 1) % 3]
		f.quad(a + p, a + q, b + q, b + p)
