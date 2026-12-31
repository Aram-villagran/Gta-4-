extends RefCounted
## Universidad en la ladera, estilo butanés: muros en talud, ventanas de marco grueso,
## franja de ladrillo con mandalas y techos rojos de alero ancho. `build` es el lado sur
## (biblioteca y explanada) y `build_norte` el lado de las facultades.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")

const TALUD := 0.075
const MURO := [F.Layer.STUCCO, Color(0.86, 0.77, 0.63)]
const MARCO := Color(0.93, 0.9, 0.82)
const BANDA := Color(0.62, 0.27, 0.2)
const ORO := Color(0.9, 0.68, 0.26)
const TEJA := Color(0.56, 0.27, 0.21)
const PASTO := Color(0.3, 0.44, 0.2)
const PISO := 3.8

## Cada edificio: caja al pie, niveles y si lleva linterna.
const SUR := [[[-52.0, 52.0, -62.0, -22.0], 6, true], [[-150.0, -84.0, -30.0, -2.0], 3, false], [[92.0, 118.0, -44.0, 34.0], 4, true], [[-170.0, -142.0, 24.0, 84.0], 3, false]]
const NORTE := [[[-160.0, -84.0, -40.0, -8.0], 4, true], [[-56.0, -26.0, -60.0, 24.0], 3, false], [[20.0, 110.0, -52.0, -20.0], 5, true], [[136.0, 164.0, -30.0, 50.0], 3, false]]


static func build(f: F, lod: int) -> void:
	_lado(f, lod, SUR, [-197.0, 199.0, -90.0, 104.0])
	if lod > 0:
		return
	_plaza(f, 0.0, 34.0)
	Kit.texto(f, Vector3(-11.0, 4.7, -20.6), 0.0, "BIBLIOTECA", 1.6, ORO)


static func build_norte(f: F, lod: int) -> void:
	_lado(f, lod, NORTE, [-197.0, 199.0, -90.0, 90.0])
	if lod == 0:
		_plaza(f, -6.0, 58.0)


static func build_boxes() -> PackedFloat32Array:
	return _cajas(SUR)


static func norte_boxes() -> PackedFloat32Array:
	return _cajas(NORTE)


static func _cajas(edificios: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for v: Array in edificios:
		var q: Array = v[0]
		var y: float = v[1] * PISO + 2.0
		var d := y * TALUD * 0.5
		out.append_array(Kit.caja([q[0] + d, q[1] - d, q[2] + d, q[3] - d], y))
	return out


static func anchors() -> Dictionary:
	var arboles := PackedFloat32Array()
	for i in 9:
		arboles.append_array([-76.0 + i * 19.0, 88.0, i * 1.7])
	for p: Vector2 in [Vector2(-70, 8), Vector2(-60, 40), Vector2(70, 4), Vector2(74, 50), Vector2(-110, 40), Vector2(-120, 70), Vector2(150, 20), Vector2(160, 70)]:
		arboles.append_array([p.x, p.y, p.x])
	return {&"arbol": arboles, &"farol": PackedFloat32Array([-24.0, 20.0, 0.0, 24.0, 20.0, 0.0, -24.0, 54.0, 0.0, 24.0, 54.0, 0.0]),
		&"banca": PackedFloat32Array([-19.0, 34.0, PI * 0.5, 19.0, 34.0, -PI * 0.5, 0.0, 53.0, PI])}


static func _lado(f: F, lod: int, edificios: Array, lote: Array) -> void:
	Kit.suelo(f, lote, 0.165, F.Layer.DIRT, PASTO)
	for v: Array in edificios:
		var q: Array = v[0]
		if lod == 0:
			Kit.suelo(f, [q[0] - 5.0, q[1] + 5.0, q[2] - 5.0, q[3] + 5.0], 0.18, F.Layer.CONCRETE, Color(0.84, 0.76, 0.64))
		_edificio(f, q, v[1], v[2], lod)


static func _edificio(f: F, q: Array, pisos: int, linterna: bool, lod: int) -> void:
	var home := f.xf
	var ancho: float = q[1] - q[0]
	var fondo: float = q[3] - q[2]
	var alto := pisos * PISO + 0.6
	var tope := alto + 1.7
	var base := home * Transform3D(Basis.IDENTITY, Vector3(q[0], 0.0, q[3]))
	for lado in 4:
		f.xf = C.cara(base, ancho, fondo, lado)
		_muro(f, ancho if lado % 2 == 0 else fondo, alto, tope, pisos, lod, lado)
	f.xf = home
	var d := tope * TALUD
	var arriba := [q[0] + d, q[1] - d, q[2] + d, q[3] - d]
	Kit.faldon(f, arriba, tope, 3.4, 3.0, TEJA)
	if not linterna:
		return
	var cx: float = (q[0] + q[1]) * 0.5
	var cz: float = (q[2] + q[3]) * 0.5
	C.pinta(f, MURO)
	f.box(Vector3(cx, tope + 3.4, cz), Vector3(11.0, 5.0, 11.0), "bt")
	f.paint(F.Layer.BRICK_RED, BANDA)
	f.box(Vector3(cx, tope + 5.4, cz), Vector3(11.4, 1.0, 11.4), "bt")
	Kit.faldon(f, [cx - 5.6, cx + 5.6, cz - 5.5, cz + 5.5], tope + 5.9, 2.6, 2.0, TEJA)
	f.paint(F.Layer.SMOOTH, ORO, F.Mode.METAL, 220, 70)
	f.lathe(Vector3(cx, tope + 8.4, cz), PackedVector2Array([Vector2(0.5, 0.0), Vector2(0.6, 0.6), Vector2(0.2, 1.1), Vector2(0.0, 2.6)]), 8)


## Un lado en talud: el paño se mete TALUD por metro y las ventanas quedan a plomo.
static func _muro(f: F, largo: float, alto: float, tope: float, pisos: int, lod: int, lado: int) -> void:
	var d := tope * TALUD
	var n := maxi(2, roundi((largo - 6.0) / 7.0))
	f.ambient(0.62, 1.0)
	if lod > 0:
		f.paint(MURO[0], MURO[1], F.Mode.FACADE, 70, 90)
	else:
		C.pinta(f, MURO)
	f.quad(Vector3.ZERO, Vector3(largo, 0, 0), Vector3(largo - d, tope, -d), Vector3(d, tope, -d))
	var a := alto * TALUD
	f.paint(F.Layer.BRICK_RED, BANDA)
	f.quad(Vector3(a - 0.1, alto, 0.12 - a), Vector3(largo - a + 0.1, alto, 0.12 - a), Vector3(largo - d + 0.1, tope, 0.12 - d), Vector3(d - 0.1, tope, 0.12 - d))
	if lod > 0:
		return
	f.paint(F.Layer.SMOOTH, MARCO)
	C.saliente(f, a - 0.2, largo - a + 0.2, alto - 0.25, alto + 0.05, -a, 0.25 - a)
	for i in n:
		var x := lerpf(5.0, largo - 5.0, float(i) / (n - 1))
		_mandala(f, Vector3(x, (alto + tope) * 0.5, 0.17 - (a + d) * 0.5))
		for p in pisos:
			if p == 0 and lado == 0 and i == n / 2:
				_puerta(f, x)
			elif p == pisos - 1:
				_ventana(f, x, 2.3, p * PISO + 1.0, p * PISO + 3.3, i + p * 7 + lado * 31)
			else:
				_ventana(f, x, 1.1, p * PISO + 1.2, p * PISO + 3.2, i + p * 7 + lado * 31)


static func _ventana(f: F, x: float, medio: float, y0: float, y1: float, semilla: int) -> void:
	var z := 0.18 - y0 * TALUD
	var dentro := -y1 * TALUD - 0.05
	f.paint(F.Layer.SMOOTH, MARCO)
	C.saliente(f, x - medio - 0.45, x + medio + 0.45, y1, y1 + 0.36, dentro, z + 0.25, "tb")
	C.saliente(f, x - medio - 0.24, x + medio + 0.24, y0 - 0.24, y1, dentro, z - 0.04, "tlr")
	f.paint(F.Layer.SMOOTH, Color(0.2, 0.26, 0.28), F.Mode.GLASS, (semilla * 53) % 256, 70)
	var n := 1 if medio < 1.2 else 3
	for i in n + 1:
		var a := x - medio + 2.0 * medio * i / (n + 1)
		C.pano(f, a + 0.05, a + 2.0 * medio / (n + 1) - 0.05, y0, y1 - 0.06, z - 0.02)


static func _mandala(f: F, c: Vector3) -> void:
	for r: Array in [[0.62, MARCO], [0.44, ORO]]:
		f.paint(F.Layer.SMOOTH, r[1])
		c.z += 0.012
		for i in 4:
			var a := i * TAU / 4.0
			f.quad(c, c + Vector3(cos(a), sin(a), 0) * r[0], c + Vector3(cos(a + TAU * 0.125), sin(a + TAU * 0.125), 0) * r[0], c + Vector3(cos(a + TAU * 0.25), sin(a + TAU * 0.25), 0) * r[0])


## Portal con pilares gruesos, dintel dorado y tejadillo propio.
static func _puerta(f: F, x: float) -> void:
	C.pinta(f, MURO)
	for lado: float in [-1.0, 1.0]:
		f.box(Vector3(x + lado * 3.0, 2.0, 1.6), Vector3(1.2, 4.0, 1.2))
	f.paint(F.Layer.BRICK_RED, BANDA)
	f.box(Vector3(x, 4.5, 1.1), Vector3(8.0, 1.0, 2.6), "")
	f.paint(F.Layer.SMOOTH, ORO)
	C.saliente(f, x - 4.05, x + 4.05, 4.0, 4.14, -0.2, 2.45)
	Kit.faldon(f, [x - 4.0, x + 4.0, -0.4, 2.4], 5.0, 1.3, 1.0, TEJA)
	f.paint(F.Layer.SMOOTH, Color(0.2, 0.26, 0.28), F.Mode.GLASS, 77, 220)
	C.pano(f, x - 2.4, x + 2.4, 0.18, 3.6, 0.03)
	f.paint(F.Layer.SMOOTH, MARCO)
	for k: float in [-2.4, -0.06, 2.3]:
		C.saliente(f, x + k, x + k + 0.12, 0.18, 3.6, 0.0, 0.1, "lr")


## Glorieta de piedra con andadores en cruz y un molino de oración.
static func _plaza(f: F, x: float, z: float) -> void:
	Kit.suelo(f, [x - 4.0, x + 4.0, -18.0, z + 32.0], 0.185, F.Layer.ASHLAR, Color(0.86, 0.74, 0.62))
	Kit.suelo(f, [-90.0, 90.0, z - 3.0, z + 3.0], 0.182, F.Layer.ASHLAR, Color(0.86, 0.74, 0.62))
	f.paint(F.Layer.ASHLAR, Color(0.9, 0.8, 0.68))
	f.ambient(0.9, 1.0)
	f.lathe(Vector3(x, 0.15, z), PackedVector2Array([Vector2(16.0, 0.0), Vector2(16.0, 0.06), Vector2(0.0, 0.07)]), 24)
	f.lathe(Vector3(x, 0.2, z), PackedVector2Array([Vector2(3.2, 0.0), Vector2(3.0, 0.7), Vector2(2.4, 0.7), Vector2(2.4, 0.4), Vector2(0.0, 0.4)]), 16)
	C.pinta(f, MURO)
	f.lathe(Vector3(x, 0.6, z), PackedVector2Array([Vector2(1.2, 0.0), Vector2(0.9, 2.2), Vector2(0.0, 2.2)]), 4, TAU, PI * 0.25)
	f.paint(F.Layer.BRICK_RED, BANDA)
	f.lathe(Vector3(x, 2.8, z), PackedVector2Array([Vector2(1.0, 0.0), Vector2(1.0, 0.6), Vector2(0.0, 0.6)]), 4, TAU, PI * 0.25)
	f.paint(F.Layer.ROOF_TILE, TEJA)
	f.lathe(Vector3(x, 3.4, z), PackedVector2Array([Vector2(1.8, 0.0), Vector2(0.0, 1.2)]), 4, TAU, PI * 0.25)
