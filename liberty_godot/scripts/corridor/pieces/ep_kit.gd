extends RefCounted
## Volúmenes de los edificios emblemáticos de El Paso: un prisma con planta baja, pisos,
## cornisa, pretil y azotea por las cuatro caras, y su versión lejana con los mismos vanos.
##
## `v` = caja [x0, x1, z0, z1] en la pieza, e (estilo), pisos, y opcionales y0, pb (alto de
## la planta baja), alto, crujia, vano, antepecho, dintel, hoja, perfil, pretil, tienda
## (planta baja con aparadores), ciegas (caras sin vanos), ocultas (caras que no se dibujan).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Lejano := preload("res://scripts/corridor/lots/lejano.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const PIEDRA := [F.Layer.ASHLAR, Color(0.97, 0.93, 0.85)]
const LADRILLO := [F.Layer.BRICK_RED, Color(1.0, 0.88, 0.82)]
const CAFE := [F.Layer.BRICK_TAN, Color(0.96, 0.86, 0.74)]
const BRONCE := Color(0.2, 0.15, 0.1)
const VERDE := Color(0.12, 0.22, 0.17)


static func alto(v: Dictionary) -> float:
	return v.get("pb", 0.0) + v["pisos"] * v.get("alto", 3.0) + v.get("pretil", 1.1)


static func cuerpo(f: F, lod: int, v: Dictionary) -> void:
	var home := f.xf
	var q: Array = v["caja"]
	var ancho: float = q[1] - q[0]
	var fondo: float = q[3] - q[2]
	var base := home * Transform3D(Basis.IDENTITY, Vector3(q[0], v.get("y0", 0.0), q[3]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([q[0], q[2], v["pisos"]])
	for lado: int in 4:
		if lado in v.get("ocultas", []):
			continue
		f.xf = C.cara(base, ancho, fondo, lado)
		var largo := ancho if lado % 2 == 0 else fondo
		if lado in v.get("ciegas", []):
			C.pinta(f, v["e"]["ciego"])
			f.ambient(0.7, 1.0)
			C.pano(f, 0.0, largo, 0.0, alto(v), 0.0)
			_corona(f, v, largo, lod)
		elif lod == 0:
			_cara(f, v, rng, largo)
		else:
			Lejano.vanos(f, v["e"]["muro"], largo, alto(v) - (0.7 if lod == 1 else 0.0))
			_corona(f, v, largo, lod)
	f.xf = base
	_techo(f, v, ancho, fondo, lod)
	f.xf = home


static func _cara(f: F, v: Dictionary, rng: RandomNumberGenerator, largo: float) -> void:
	var e: Dictionary = v["e"]
	var pb: float = v.get("pb", 0.0)
	var piso: float = v.get("alto", 3.0)
	var n := maxi(1, roundi(largo / v.get("crujia", 3.6)))
	var p := {"n": n, "vano": minf(v.get("vano", 1.6), largo / n - 0.6), "antepecho": v.get("antepecho", 0.95),
		"dintel": v.get("dintel", 2.35), "hoja": v.get("hoja", "guillotina"), "repison": 0.08, "riel": true}
	if pb > 0.0:
		_planta(f, v, rng, largo, pb)
	if v["pisos"] > 0 and v.get("reticula", false):
		Fachada.columnas(f, e, rng, largo, pb, v["pisos"], p)
	elif v["pisos"] > 0:
		Vanos.trama(f, e, rng, largo, pb, v["pisos"], piso, p)
	C.pinta(f, e["muro"])
	f.ambient(0.9, 1.0)
	C.pano(f, 0.0, largo, pb + v["pisos"] * piso, alto(v), 0.0)
	_corona(f, v, largo, 0)


## Planta baja: aparadores y puerta, o ventanas altas entre pilastras si no es tienda.
static func _planta(f: F, v: Dictionary, rng: RandomNumberGenerator, largo: float, pb: float) -> void:
	var e: Dictionary = v["e"]
	var n := maxi(1, roundi(largo / v.get("crujia_pb", 5.2)))
	var crujia := largo / n
	var tipo := "aparador" if v.get("tienda", true) else "ventana"
	var huecos := []
	for i in n:
		var entra := i == n / 2
		var medio := minf(crujia * 0.5 - 0.55, 1.6 if entra else 4.0)
		var x := (i + 0.5) * crujia
		huecos.append([x - medio, x + medio, "local" if entra else tipo])
	Vanos.planta(f, e, rng, largo, 0.0, pb, minf(pb - 0.9, 3.6), huecos)
	for i in n + 1:
		Fachada.pilastra(f, e["adorno"], clampf(i * crujia, 0.4, largo - 0.4), 0.0, pb - 0.35, 0.7, 0.14)
	Remates.cornisa(f, e["adorno"], largo, pb - 0.36, Remates.SENCILLA, 1.0, 1.0)


static func _corona(f: F, v: Dictionary, largo: float, lod: int) -> void:
	var e: Dictionary = v["e"]
	var h := alto(v)
	var perfil: Array[Vector2] = v.get("perfil", Remates.TEXANA)
	if lod == 0:
		Remates.cornisa(f, e["adorno"], largo, h - 0.2 - perfil[-1].y, perfil, 1.0, 1.0)
	elif lod == 1:
		C.pinta(f, e["adorno"])
		f.ambient(0.85, 1.0)
		f.quad(Vector3(-0.1, h - 0.75, 0.05), Vector3(largo + 0.1, h - 0.75, 0.05), Vector3(largo + 0.35, h, 0.35), Vector3(-0.35, h, 0.35))


static func _techo(f: F, v: Dictionary, ancho: float, fondo: float, lod: int) -> void:
	var h := alto(v)
	if lod == 0:
		Remates.azotea(f, v["e"]["ciego"], ancho, fondo, h - minf(v.get("pretil", 1.1), 0.9), h)
	else:
		f.paint(F.Layer.CONCRETE, Color(0.66, 0.63, 0.58))
		f.ambient(0.9, 0.9)
		C.encima(f, 0.0, ancho, h, -fondo, 0.0)


## Trastos de azotea sobre la caja `q` a la altura `y`: caseta, aires y ductos.
static func equipos(f: F, q: Array, y: float, m: Array) -> void:
	var medio := Vector3((q[0] + q[1]) * 0.5, y, (q[2] + q[3]) * 0.5)
	C.pinta(f, m)
	f.ambient(0.6, 1.0)
	f.box(medio + Vector3(0.0, 1.6, 0.0), Vector3(5.0, 3.2, 4.0))
	for i in 3:
		Remates.clima(f, Vector3(lerpf(q[0] + 2.5, q[1] - 2.5, i / 2.0), y, q[2] + 3.0 + i), 1.3)


## Tanque de agua de madera sobre patas de acero, el de las azoteas del centro.
static func tanque(f: F, p: Vector3, escala := 1.0) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.13, 0.12, 0.12), F.Mode.METAL, 120, 150)
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var pie := Vector3(c.x, 0.0, c.y) * 1.25 * escala
		C.barra(f, p + pie, p + pie * 0.9 + Vector3(0.0, 3.2 * escala, 0.0), 0.16)
	f.paint(F.Layer.CORRUGATED, Color(0.42, 0.29, 0.19))
	f.ambient(0.6, 1.0)
	f.lathe(p, PackedVector2Array([Vector2(0.0, 3.2), Vector2(1.75, 3.2), Vector2(1.7, 6.4), Vector2(1.95, 6.4), Vector2(0.0, 7.7)]) if is_equal_approx(escala, 1.0)
		else PackedVector2Array([Vector2(1.75, 3.2) * escala, Vector2(1.7, 6.4) * escala, Vector2(0.0, 7.7) * escala]), 10)


static func texto(f: F, p: Vector3, yaw: float, dice: String, tam: float, color: Color, neon := false) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis(Vector3.UP, yaw), p)
	if neon:
		f.paint(F.Layer.SMOOTH, color, F.Mode.NEON, 0, 150)
	else:
		f.paint(F.Layer.SMOOTH, color)
	f.ambient(1.0, 1.0)
	Letras.write(f, dice, tam, tam * 0.15)
	f.xf = home


## Piso rectangular [x0, x1, z0, z1] mirando arriba.
static func suelo(f: F, q: Array, y: float, layer: F.Layer, color: Color) -> void:
	f.paint(layer, color)
	f.ambient(0.95, 0.95)
	C.encima(f, q[0], q[1], y, q[2], q[3])


## Árbol de sombra de plaza: tronco y dos copas facetadas.
static func caja(q: Array, h: float, y0 := 0.0) -> PackedFloat32Array:
	return PackedFloat32Array([(q[0] + q[1]) * 0.5, y0 + h * 0.5, (q[2] + q[3]) * 0.5, q[1] - q[0], h, q[3] - q[2], 0.0])


## Techo de cuatro aguas sobre la caja `q`, con alero `vuelo` y sofito. Pide x más largo que z
## o al revés: la cumbrera sigue el lado largo.
static func faldon(f: F, q: Array, y: float, sube: float, vuelo: float, color: Color) -> void:
	var a := Vector3(q[0] - vuelo, y, q[3] + vuelo)
	var b := Vector3(q[1] + vuelo, y, q[3] + vuelo)
	var c := Vector3(q[1] + vuelo, y, q[2] - vuelo)
	var d := Vector3(q[0] - vuelo, y, q[2] - vuelo)
	if b.x - a.x < a.z - d.z:
		var giro := a
		a = b
		b = c
		c = d
		d = giro
	var medio := a.distance_to(d) * 0.5
	var eje := (b - a).normalized() * medio
	var p := (a + d) * 0.5 + eje + Vector3(0.0, sube, 0.0)
	var r := (b + c) * 0.5 - eje + Vector3(0.0, sube, 0.0)
	f.paint(F.Layer.ROOF_TILE, color)
	f.ambient(0.95, 1.0)
	f.quad(a, b, r, p)
	f.quad(c, d, p, r)
	f.tri(b, c, r)
	f.tri(d, a, p)
	f.paint(F.Layer.SMOOTH, Color(0.36, 0.25, 0.18))
	f.ambient(0.5, 0.6)
	f.quad(d, c, b, a)
