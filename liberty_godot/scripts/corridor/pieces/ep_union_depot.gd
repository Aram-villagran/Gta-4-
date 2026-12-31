extends RefCounted
## Union Depot: estación de ladrillo con salón central, alas bajas y torre campanario,
## su patio de vías con andenes y carga, y la parada del tranvía histórico al oriente.
## Lote de 193 por 279 m. La estación mira al oriente (+X).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")
const Vias := preload("res://scripts/corridor/pieces/ep_vias.gd")

const CENTRO := Vector3(50.0, 0.15, 0.0)
const SALON := [-20.0, 20.0, -12.0, 12.0]
const ALAS := [[-44.0, -20.0, -9.0, 9.0], [20.0, 40.0, -9.0, 9.0]]
const TORRE := [20.0, 28.0, 4.0, 12.0]
const ROJO := [F.Layer.BRICK_RED, Color(1.0, 0.88, 0.82)]
const VIAS: Array[float] = [-72.0, -62.0, -46.0, -36.0, -10.0, 0.0]
const TINTES: Array[Color] = [Color(0.5, 0.19, 0.12), Color(0.24, 0.33, 0.42), Color(0.62, 0.42, 0.14), Color(0.28, 0.36, 0.26), Color(0.55, 0.52, 0.48)]
const TRANVIA := 88.0
const TEJA := Color(0.74, 0.44, 0.34)


static func build(f: F, lod: int) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, PI * 0.5), CENTRO)
	_estacion(f, lod)
	f.xf = home
	_patio(f, lod)
	Vias.tranvia(f, Vector3(TRANVIA, 0.1, 34.0), Color(0.16, 0.42, 0.34), lod)
	if lod > 0:
		return
	Vias.via_calle(f, TRANVIA, -141.0, 137.0, 0.17)
	Vias.catenaria(f, TRANVIA, -141.0, 137.0)
	_parada(f)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var giro := Transform3D(Basis(Vector3.UP, PI * 0.5), CENTRO)
	for v: Array in [[SALON, 13.0], [ALAS[0], 6.0], [ALAS[1], 6.0], [TORRE, 30.0]]:
		var q: Array = v[0]
		var c := giro * Vector3((q[0] + q[1]) * 0.5, v[1] * 0.5, (q[2] + q[3]) * 0.5)
		out.append_array([c.x, c.y, c.z, q[1] - q[0], v[1], q[3] - q[2], PI * 0.5])
	out.append_array(Kit.caja([-7.5, -2.5, -100.0, 60.0], 0.7))
	out.append_array(Kit.caja([4.0, 10.0, -100.0, 60.0], 0.7))
	out.append_array(Kit.caja([TRANVIA - 1.3, TRANVIA + 1.3, 27.0, 41.0], 3.2))
	for v: Array in _trenes():
		out.append_array(Kit.caja([v[0] - 1.5, v[0] + 1.5, v[1], v[2]], 4.5))
	return out


static func anchors() -> Dictionary:
	var arboles := PackedFloat32Array()
	for i in 7:
		arboles.append_array([74.0, -120.0 + i * 38.0, i * 1.3])
	return {&"arbol": arboles, &"farol": PackedFloat32Array([70.0, -30.0, 0.0, 70.0, 30.0, 0.0, 70.0, -62.0, 0.0, 70.0, 62.0, 0.0]),
		&"banca": PackedFloat32Array([68.0, -18.0, -PI * 0.5, 68.0, 18.0, -PI * 0.5])}


## Trenes estacionados: vía, principio y final en z.
static func _trenes() -> Array[Array]:
	return [[-72.0, -110.0, -20.0], [-62.0, 10.0, 100.0], [-46.0, -60.0, 45.0], [-10.0, -90.0, -30.0]]


static func _estilo() -> Dictionary:
	return Fachada.estilo(ROJO, Kit.PIEDRA, Color(0.88, 0.84, 0.74), Color(0.24, 0.13, 0.08), {"base": Kit.PIEDRA, "luz": 0.35})


static func _estacion(f: F, lod: int) -> void:
	var e := _estilo()
	Kit.cuerpo(f, lod, {"caja": SALON, "e": e, "pb": 5.4, "pisos": 2, "alto": 3.5, "crujia": 5.0, "vano": 2.8, "dintel": 2.9,
		"hoja": "pareada", "pretil": 0.5, "perfil": Remates.TEXANA, "tienda": false})
	Kit.faldon(f, SALON, 12.6, 5.0, 1.2, TEJA)
	for q: Array in ALAS:
		Kit.cuerpo(f, lod, {"caja": q, "e": e, "pb": 5.2, "pisos": 0, "crujia": 4.4, "pretil": 0.4, "perfil": Remates.SENCILLA, "tienda": false})
		Kit.faldon(f, q, 5.5, 2.6, 1.2, TEJA)
	_torre(f, e, lod)
	if lod == 0:
		_portico(f, e)
		Kit.texto(f, Vector3(-6.0, 11.4, 12.5), 0.0, "UNION DEPOT", 0.95, Color(0.86, 0.72, 0.42))


## Torre de ladrillo con carátula de reloj, campanario abierto y aguja.
static func _torre(f: F, e: Dictionary, lod: int) -> void:
	var c := Vector3((TORRE[0] + TORRE[1]) * 0.5, 0.0, (TORRE[2] + TORRE[3]) * 0.5)
	C.pinta(f, ROJO)
	f.ambient(0.6, 1.0)
	f.box(c + Vector3(0.0, 11.5, 0.0), Vector3(8.0, 23.0, 8.0))
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		f.box(c + Vector3(s.x * 3.2, 25.7, s.y * 3.2), Vector3(1.6, 5.0, 1.6), "bt")
	C.pinta(f, Kit.PIEDRA)
	for y: float in [5.4, 16.8, 23.1, 28.4]:
		f.box(c + Vector3(0.0, y, 0.0), Vector3(8.8, 0.6, 8.8), "")
	f.paint(F.Layer.ROOF_TILE, Color(0.36, 0.4, 0.38))
	f.lathe(c + Vector3(0.0, 28.7, 0.0), PackedVector2Array([Vector2(5.9, 0.0), Vector2(3.2, 3.4), Vector2(0.0, 13.0)]), 4, TAU, PI * 0.25)
	if lod > 0:
		return
	Remates.antena(f, c + Vector3(0.0, 41.4, 0.0), 2.4)
	var home := f.xf
	for lado in 4:
		f.xf = C.cara(home * Transform3D(Basis.IDENTITY, Vector3(TORRE[0], 0.0, TORRE[3])), 8.0, 8.0, lado)
		Vanos.arco(f, e, 1.6, 6.4, 25.4, 28.1, 2.1, 0.9, 10)
		for x: float in [0.2, 7.0]:
			C.pinta(f, ROJO)
			C.saliente(f, x, x + 0.8, 5.7, 22.8, 0.0, 0.22, "lr")
		for y: float in [7.4, 11.8]:
			f.paint(F.Layer.SMOOTH, Color(0.3, 0.36, 0.4), F.Mode.GLASS, lado * 50, 90)
			C.pano(f, 3.2, 4.8, y, y + 2.8, 0.03)
			C.pinta(f, Kit.PIEDRA)
			C.saliente(f, 2.9, 5.1, y - 0.3, y, 0.0, 0.25)
			C.saliente(f, 2.9, 5.1, y + 2.8, y + 3.2, 0.0, 0.2)
		_reloj(f, Vector3(4.0, 20.0, 0.06))
	f.xf = home


static func _reloj(f: F, c: Vector3) -> void:
	for i in 16:
		var a := i * TAU / 16.0
		var b := (i + 1) * TAU / 16.0
		f.paint(F.Layer.SMOOTH, Color(0.96, 0.93, 0.82), F.Mode.LAMP, 0, 40)
		f.tri(c, c + Vector3(cos(a), sin(a), 0.0) * 1.7, c + Vector3(cos(b), sin(b), 0.0) * 1.7)
		C.pinta(f, Kit.PIEDRA)
		f.beam(c + Vector3(cos(a), sin(a), 0.0) * 1.85, c + Vector3(cos(b), sin(b), 0.0) * 1.85, 0.34, 0.3, Vector3.BACK)
	f.paint(F.Layer.SMOOTH, Color(0.08, 0.08, 0.08))
	f.beam(c + Vector3(0, 0, 0.05), c + Vector3(0.7, 0.6, 0.05), 0.14, 0.05, Vector3.BACK)
	f.beam(c + Vector3(0, 0, 0.06), c + Vector3(-0.35, 1.35, 0.06), 0.1, 0.05, Vector3.BACK)


## Pórtico de cinco arcos frente al salón.
static func _portico(f: F, e: Dictionary) -> void:
	var home := f.xf
	for i in 5:
		f.xf = home * Transform3D(Basis.IDENTITY, Vector3(-15.0 + i * 6.0, 0.0, 15.6))
		C.pinta(f, ROJO)
		f.ambient(0.6, 1.0)
		C.saliente(f, 0.0, 0.9, 0.0, 3.0, -0.8, 0.0, "lr")
		C.saliente(f, 5.1, 6.0, 0.0, 3.0, -0.8, 0.0, "lr")
		Vanos.arco(f, e, 0.0, 6.0, 3.0, 5.6, 2.1, 0.8, 10)
	f.xf = home
	C.pinta(f, Kit.PIEDRA)
	f.box(Vector3(0.0, 5.8, 13.9), Vector3(31.0, 0.5, 4.2), "")
	f.box(Vector3(0.0, 0.1, 14.2), Vector3(32.0, 0.2, 4.4), "bn")


static func _patio(f: F, lod: int) -> void:
	Kit.suelo(f, [-96.0, 12.0, -141.0, 137.0], 0.16, F.Layer.DIRT, Color(0.72, 0.62, 0.54))
	Kit.suelo(f, [12.0, 96.0, -141.0, 137.0], 0.16, F.Layer.CONCRETE, Color(0.76, 0.7, 0.62))
	for x in VIAS:
		Vias.via(f, x, -141.0, 137.0, lod)
	Vias.anden(f, [-7.5, -2.5, -100.0, 60.0], lod)
	Vias.anden(f, [4.0, 10.0, -100.0, 60.0], lod)
	var k := 0
	for v: Array in _trenes():
		var z: float = v[1] + 7.0
		while z <= v[2] - 6.0:
			Vias.vagon(f, v[0], z, k % 2, TINTES[k % TINTES.size()], lod)
			z += 15.0
			k += 1
	if lod == 0:
		Kit.tanque(f, Vector3(-86.0, 0.15, -40.0), 1.9)


## Paradero del tranvía: andén bajo, techo ligero y letrero.
static func _parada(f: F) -> void:
	f.paint(F.Layer.CONCRETE, Color(0.85, 0.8, 0.7))
	f.ambient(0.8, 1.0)
	f.box(Vector3(TRANVIA - 3.6, 0.22, 34.0), Vector3(3.0, 0.14, 18.0), "b")
	f.paint(F.Layer.SMOOTH, Color(0.12, 0.26, 0.22), F.Mode.METAL, 110, 130)
	for z: float in [28.0, 34.0, 40.0]:
		C.barra(f, Vector3(TRANVIA - 4.8, 0.2, z), Vector3(TRANVIA - 4.8, 3.3, z), 0.14)
	f.box(Vector3(TRANVIA - 3.9, 3.35, 34.0), Vector3(2.4, 0.14, 14.0), "")
	f.box(Vector3(TRANVIA - 4.7, 0.7, 34.0), Vector3(0.5, 0.1, 6.0), "")
	Kit.texto(f, Vector3(TRANVIA - 3.9, 3.5, 41.1), 0.0, "STREETCAR", 0.42, Color(0.92, 0.88, 0.76))
