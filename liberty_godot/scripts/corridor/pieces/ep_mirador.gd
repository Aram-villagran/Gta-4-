extends RefCounted
## Mirador de Scenic Drive: terraza de piedra a 2.4 m con vista al sur, escalinata,
## telescopios, refugio, peñas de la montaña detrás y estacionamiento. Lote de 188 m de lado.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")

const ALTO := 2.4
const TERRAZA := [-80.0, 30.0, 18.0, 74.0]
const GRADAS := 16
const HUELLA := 0.36
const ESCALERA := [34.0, 58.0]
const PIEDRA := [F.Layer.ASHLAR, Color(0.86, 0.72, 0.58)]
const PENA := Color(0.72, 0.56, 0.44)


static func build(f: F, lod: int) -> void:
	_piso(f)
	_penas(f, lod)
	if lod > 0:
		return
	_parapeto(f)
	_escalinata(f)
	_refugio(f)
	_lugar(f)


static func build_boxes() -> PackedFloat32Array:
	var out := Kit.caja(TERRAZA, ALTO)
	for i in GRADAS - 1:
		var x: float = TERRAZA[1] + (GRADAS - 1 - i) * HUELLA
		out.append_array(Kit.caja([x - HUELLA, x, ESCALERA[0], ESCALERA[1]], 0.15 * (i + 1)))
	for q: Array in _pretiles():
		out.append_array(Kit.caja(q, ALTO + 1.0))
	out.append_array(Kit.caja([-90.0, 26.0, -88.0, 14.0], 9.0))
	out.append_array(Kit.caja([-70.0, 6.0, -80.0, -8.0], 15.0))
	return out


static func anchors() -> Dictionary:
	return {&"farol": PackedFloat32Array([44.0, 66.0, 0.0, 44.0, 26.0, 0.0, 44.0, -20.0, 0.0]), &"palma": PackedFloat32Array([90.0, 80.0, 0.0, 60.0, 84.0, 1.0])}


static func _pretiles() -> Array[Array]:
	return [[TERRAZA[0], TERRAZA[1], 73.5, 74.0], [TERRAZA[0], TERRAZA[0] + 0.5, 18.0, 73.5],
		[TERRAZA[1] - 0.5, TERRAZA[1], ESCALERA[1], 73.5], [TERRAZA[1] - 0.5, TERRAZA[1], 18.0, ESCALERA[0]]]


static func _piso(f: F) -> void:
	Kit.suelo(f, [-94.0, 94.0, -94.0, 94.0], 0.16, F.Layer.DIRT, Color(0.82, 0.68, 0.52))
	Kit.suelo(f, [46.0, 93.0, -70.0, 76.0], 0.175, F.Layer.ASPHALT, Color(0.9, 0.86, 0.8))
	C.pinta(f, PIEDRA)
	f.ambient(0.6, 1.0)
	f.box(Vector3((TERRAZA[0] + TERRAZA[1]) * 0.5, ALTO * 0.5, (TERRAZA[2] + TERRAZA[3]) * 0.5), Vector3(TERRAZA[1] - TERRAZA[0], ALTO, TERRAZA[3] - TERRAZA[2]))


## Ladera de peñas: malla escalonada con ruido fijo, a la espalda de la terraza.
static func _penas(f: F, lod: int) -> void:
	var nx := 20 if lod == 0 else 6
	var nz := 16 if lod == 0 else 4
	f.paint(F.Layer.CLIFF, PENA)
	f.ambient(0.7, 1.0)
	for i in nx:
		for k in nz:
			var p: Array[Vector3] = []
			for v: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0)]:
				p.append(_pena(float(i + v.x) / nx, float(k + v.y) / nz))
			f.quad(p[0], p[1], p[2], p[3])


static func _pena(u: float, v: float) -> Vector3:
	var borde := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
	var alto := smoothstep(0.0, 0.3, borde) * (11.0 + 6.0 * sin(u * 9.0 + 1.0) * cos(v * 7.0))
	alto += minf(borde * 14.0, 1.0) * (2.2 * sin(u * 41.0 + v * 23.0) + 1.4 * cos(v * 53.0 - u * 17.0) + 2.6)
	return Vector3(lerpf(-93.0, 29.0, u), 0.1 + maxf(alto, 0.0), lerpf(-92.0, 17.5, v))


static func _parapeto(f: F) -> void:
	for q: Array in _pretiles():
		var c := Vector3((q[0] + q[1]) * 0.5, 0.0, (q[2] + q[3]) * 0.5)
		var m := Vector3(q[1] - q[0], 0.0, q[3] - q[2])
		C.pinta(f, PIEDRA)
		f.ambient(0.75, 1.0)
		f.box(c + Vector3(0.0, ALTO + 0.42, 0.0), m + Vector3(0.0, 0.84, 0.0))
		C.pinta(f, Kit.PIEDRA)
		f.box(c + Vector3(0.0, ALTO + 0.92, 0.0), m + Vector3(0.24, 0.16, 0.24), "")
	for i in 12:
		C.pinta(f, PIEDRA)
		f.box(Vector3(TERRAZA[0] + 4.0 + i * 9.4, ALTO * 0.5, 74.3), Vector3(1.2, ALTO + 2.4, 0.9))
	for x: float in [-66.0, -44.0, -22.0, 0.0, 18.0]:
		_telescopio(f, Vector3(x, ALTO, 72.4))
	Kit.texto(f, Vector3(-40.0, 0.9, 74.8), 0.0, "SCENIC DRIVE", 1.2, Color(0.95, 0.9, 0.78))


static func _telescopio(f: F, p: Vector3) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.24, 0.3, 0.34), F.Mode.METAL, 160, 110)
	f.lathe(p, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.2, 0.08), Vector2(0.07, 0.12), Vector2(0.06, 1.15)]), 8)
	f.box(p + Vector3(0.0, 1.35, 0.0), Vector3(0.34, 0.38, 0.4), "")
	f.box(p + Vector3(0.0, 1.38, 0.36), Vector3(0.24, 0.24, 0.4), "")


static func _escalinata(f: F) -> void:
	for i in GRADAS - 1:
		var x: float = TERRAZA[1] + (GRADAS - 1 - i) * HUELLA
		var y := 0.15 * (i + 1)
		C.pinta(f, Kit.PIEDRA)
		f.ambient(0.7, 1.0)
		f.box(Vector3(x - HUELLA * 0.5, y * 0.5, (ESCALERA[0] + ESCALERA[1]) * 0.5), Vector3(HUELLA, y, ESCALERA[1] - ESCALERA[0]), "bl")
	f.paint(F.Layer.SMOOTH, Color(0.2, 0.24, 0.26), F.Mode.METAL, 150, 110)
	for z: float in [ESCALERA[0] + 0.3, 46.0, ESCALERA[1] - 0.3]:
		C.barra(f, Vector3(TERRAZA[1] + 5.6, 1.05, z), Vector3(TERRAZA[1], ALTO + 1.0, z), 0.07)
		C.barra(f, Vector3(TERRAZA[1] + 5.6, 0.1, z), Vector3(TERRAZA[1] + 5.6, 1.05, z), 0.07)


## Refugio de piedra con techo de teja y bancas.
static func _refugio(f: F) -> void:
	for x: float in [-62.0, -56.0, -50.0, -44.0]:
		for z: float in [26.0, 33.0]:
			C.pinta(f, PIEDRA)
			f.box(Vector3(x, ALTO + 1.5, z), Vector3(0.7, 3.0, 0.7))
	f.paint(F.Layer.SMOOTH, Color(0.34, 0.23, 0.16))
	for z: float in [26.0, 33.0]:
		f.box(Vector3(-53.0, ALTO + 3.15, z), Vector3(20.0, 0.3, 0.4), "")
	Kit.faldon(f, [-62.5, -43.5, 25.6, 33.4], ALTO + 3.3, 2.0, 0.8, Color(0.6, 0.32, 0.24))
	f.paint(F.Layer.CONCRETE, Color(0.8, 0.72, 0.62))
	for x: float in [-58.0, -48.0, -30.0, -10.0, 10.0]:
		f.box(Vector3(x, ALTO + 0.24, 30.0 if x < -40.0 else 64.0), Vector3(3.0, 0.48, 0.6))


static func _lugar(f: F) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.92, 0.9, 0.84), F.Mode.PAINT)
	for i in 40:
		C.encima(f, 47.0, 52.4, 0.187, -68.0 + i * 3.2, -67.88 + i * 3.2)
	f.paint(F.Layer.CONCRETE, Color(0.86, 0.8, 0.7))
	for i in 40:
		f.box(Vector3(47.2, 0.24, -66.4 + i * 3.2), Vector3(0.18, 0.14, 1.8))
