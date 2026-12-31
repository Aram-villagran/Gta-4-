extends RefCounted
## Material ferroviario de El Paso: vía sobre balasto, vagones de carga, andenes y el
## tranvía histórico con su catenaria. Todo corre a lo largo de z en el marco vigente.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")

const TROCHA := 1.435
const RIEL := [F.Layer.SMOOTH, Color(0.42, 0.36, 0.32), F.Mode.METAL, 160, 110]
const HULE := Color(0.08, 0.08, 0.09)


## Vía de patio: cama de balasto, durmientes y dos rieles.
static func via(f: F, x: float, z0: float, z1: float, lod: int) -> void:
	Kit.suelo(f, [x - 2.0, x + 2.0, z0, z1], 0.2, F.Layer.ROCK, Color(0.52, 0.46, 0.42))
	if lod > 0:
		return
	f.paint(F.Layer.DIRT, Color(0.3, 0.23, 0.19))
	for i in floori((z1 - z0) / 1.8):
		C.encima(f, x - 1.25, x + 1.25, 0.23, z0 + i * 1.8, z0 + i * 1.8 + 0.42)
	C.pinta(f, RIEL)
	for lado: float in [-0.5, 0.5]:
		f.box(Vector3(x + lado * TROCHA, 0.3, (z0 + z1) * 0.5), Vector3(0.08, 0.16, z1 - z0), "bnf")


## Vía embebida en pavimento, para el tranvía.
static func via_calle(f: F, x: float, z0: float, z1: float, y: float) -> void:
	Kit.suelo(f, [x - 1.35, x + 1.35, z0, z1], y, F.Layer.CONCRETE, Color(0.62, 0.58, 0.54))
	for lado: float in [-0.5, 0.5]:
		f.paint(F.Layer.SMOOTH, HULE)
		C.encima(f, x + lado * TROCHA - 0.09, x + lado * TROCHA + 0.09, y + 0.004, z0, z1)
		C.pinta(f, RIEL)
		C.encima(f, x + lado * TROCHA - 0.04, x + lado * TROCHA + 0.04, y + 0.01, z0, z1)


static func _bogie(f: F, x: float, z: float) -> void:
	f.paint(F.Layer.SMOOTH, HULE)
	f.ambient(0.5, 0.8)
	f.box(Vector3(x, 0.85, z), Vector3(1.9, 0.6, 2.5))
	for dz: float in [-0.85, 0.85]:
		for lado: float in [-0.75, 0.75]:
			f.box(Vector3(x + lado, 0.75, z + dz), Vector3(0.14, 0.86, 0.86))


## Furgón de costillas o plataforma con contenedor, según `tipo`.
static func vagon(f: F, x: float, z: float, tipo: int, color: Color, lod: int) -> void:
	f.paint(F.Layer.CORRUGATED if tipo == 1 else F.Layer.SMOOTH, color)
	f.ambient(0.6, 1.0)
	f.box(Vector3(x, 2.9, z), Vector3(2.9, 3.2, 14.0), "")
	if lod > 0:
		return
	_bogie(f, x, z - 5.0)
	_bogie(f, x, z + 5.0)
	f.paint(F.Layer.SMOOTH, color.darkened(0.35))
	for lado: float in [-1.0, 1.0]:
		if tipo == 0:
			for i in 5:
				f.box(Vector3(x + lado * 1.5, 2.9, z - 6.6 + i * 3.3), Vector3(0.12, 3.0, 0.12), "nf")
			f.box(Vector3(x + lado * 1.52, 2.8, z), Vector3(0.14, 2.8, 2.9), "")
		f.box(Vector3(x + lado * 1.4, 1.2, z), Vector3(0.3, 0.3, 14.4), "")


## Tranvía de los años cincuenta: caja aerodinámica en dos tonos, ventanillas corridas,
## faro, enganche y pértiga hasta el hilo.
static func tranvia(f: F, p: Vector3, tono: Color, lod: int) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis.IDENTITY, p)
	var perfil := PackedVector2Array([Vector2(-1.25, 6.4), Vector2(-0.8, 7.0), Vector2(0.8, 7.0), Vector2(1.25, 6.4),
		Vector2(1.25, -6.4), Vector2(0.8, -7.0), Vector2(-0.8, -7.0), Vector2(-1.25, -6.4)])
	f.ambient(0.7, 1.0)
	for franja: Array in [[0.45, 1.5, tono], [1.5, 1.62, Color(0.75, 0.2, 0.14)], [1.62, 1.8, Color(0.92, 0.88, 0.76)], [2.62, 2.95, Color(0.92, 0.88, 0.76)], [2.95, 3.12, tono]]:
		f.paint(F.Layer.SMOOTH, franja[2], F.Mode.METAL, 30, 90)
		f.prism(perfil, franja[0], franja[1], franja[1] > 3.0)
	f.paint(F.Layer.SMOOTH, Color(0.4, 0.5, 0.55), F.Mode.GLASS, 40, 200)
	f.prism(perfil, 1.8, 2.62, false)
	if lod == 0:
		_detalle_tranvia(f, tono)
	f.xf = home


static func _detalle_tranvia(f: F, tono: Color) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.92, 0.88, 0.76))
	for i in 12:
		for lado: float in [-1.26, 1.26]:
			f.box(Vector3(lado, 2.21, -6.3 + i * 1.145), Vector3(0.05, 0.84, 0.16), "nftb")
	f.paint(F.Layer.SMOOTH, tono.darkened(0.3))
	f.box(Vector3(0.0, 3.22, 0.0), Vector3(1.3, 0.2, 9.0), "b")
	for z: float in [-3.6, 3.6]:
		_bogie(f, 0.0, z)
	for s: float in [-1.0, 1.0]:
		f.paint(F.Layer.SMOOTH, Color(1.0, 0.92, 0.7) if s > 0.0 else Color(0.9, 0.1, 0.05), F.Mode.LAMP, 0, 160)
		f.box(Vector3(0.0, 1.35, s * 7.02), Vector3(0.36, 0.36, 0.1))
	for lado: float in [-1.27, 1.27]:
		f.paint(F.Layer.SMOOTH, Color(0.5, 0.58, 0.6), F.Mode.GLASS, 90, 255)
		f.box(Vector3(lado, 1.7, 5.3), Vector3(0.05, 2.1, 1.2), "nftb")
	f.paint(F.Layer.SMOOTH, HULE)
	C.barra(f, Vector3(0.0, 3.3, -0.5), Vector3(0.0, 5.6, -4.6), 0.07)


## Postes con ménsula y el hilo de contacto a 5.6 m.
static func catenaria(f: F, x: float, z0: float, z1: float) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.1, 0.2, 0.16), F.Mode.METAL, 110, 130)
	f.ambient(0.8, 1.0)
	f.box(Vector3(x, 5.62, (z0 + z1) * 0.5), Vector3(0.04, 0.04, z1 - z0), "nf")
	var n := maxi(1, roundi((z1 - z0) / 34.0))
	for i in n + 1:
		var z := lerpf(z0 + 2.0, z1 - 2.0, float(i) / n)
		f.lathe(Vector3(x - 2.2, 0.15, z), PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.2, 0.7), Vector2(0.11, 0.8), Vector2(0.08, 6.4), Vector2(0.0, 6.7)]), 8)
		C.barra(f, Vector3(x - 2.2, 6.0, z), Vector3(x + 0.1, 5.75, z), 0.07)


## Andén techado con columnas de fierro.
static func anden(f: F, q: Array, lod: int) -> void:
	f.paint(F.Layer.CONCRETE, Color(0.78, 0.72, 0.64))
	f.ambient(0.7, 0.95)
	var cx: float = (q[0] + q[1]) * 0.5
	var cz: float = (q[2] + q[3]) * 0.5
	f.box(Vector3(cx, 0.42, cz), Vector3(q[1] - q[0], 0.56, q[3] - q[2]))
	f.paint(F.Layer.CORRUGATED, Color(0.5, 0.28, 0.22))
	f.quad(Vector3(q[0] - 0.4, 4.9, q[3]), Vector3(cx, 4.4, q[3]), Vector3(cx, 4.4, q[2]), Vector3(q[0] - 0.4, 4.9, q[2]))
	f.quad(Vector3(cx, 4.4, q[3]), Vector3(q[1] + 0.4, 4.9, q[3]), Vector3(q[1] + 0.4, 4.9, q[2]), Vector3(cx, 4.4, q[2]))
	f.quad(Vector3(cx, 4.3, q[3]), Vector3(q[0] - 0.4, 4.8, q[3]), Vector3(q[0] - 0.4, 4.8, q[2]), Vector3(cx, 4.3, q[2]))
	f.quad(Vector3(q[1] + 0.4, 4.8, q[3]), Vector3(cx, 4.3, q[3]), Vector3(cx, 4.3, q[2]), Vector3(q[1] + 0.4, 4.8, q[2]))
	if lod > 0:
		return
	f.paint(F.Layer.SMOOTH, Color(0.12, 0.22, 0.18), F.Mode.METAL, 110, 140)
	for i in floori((q[3] - q[2]) / 8.0):
		var z: float = q[2] + 4.0 + i * 8.0
		f.box(Vector3(cx, 2.5, z), Vector3(0.24, 3.7, 0.24), "bt")
		for s: float in [-1.0, 1.0]:
			f.beam(Vector3(cx, 3.4, z), Vector3(cx + s * (q[1] - cx), 4.75, z), 0.1, 0.16)
	f.paint(F.Layer.SMOOTH, Color(0.95, 0.76, 0.2), F.Mode.PAINT)
	for x: float in [q[0] + 0.45, q[1] - 0.45]:
		C.encima(f, x - 0.12, x + 0.12, 0.71, q[2], q[3])
