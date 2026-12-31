extends RefCounted
## Palacio de Justicia del condado: torre de vidrio de trece niveles con frente curvo,
## costados de concreto, basamento de piedra y plaza con escalinata, fuente y arbolado.
## Lote de 103 por 133 m con el frente principal al sur (+Z).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")

const PODIO := [-48.0, 48.0, -63.0, 14.0]
const TORRE := [-34.0, 34.0, -52.0, -14.0]
const ALTO := 54.0
const NIVELES := 12
const ARISTAS := 14
const VIDRIO := Color(0.2, 0.36, 0.46)
const CLARO := [F.Layer.CONCRETE, Color(0.94, 0.89, 0.8)]


static func build(f: F, lod: int) -> void:
	var e := Fachada.estilo(CLARO, Kit.PIEDRA, Color(0.25, 0.28, 0.3), Color(0.2, 0.22, 0.24), {"luz": 0.4})
	Kit.cuerpo(f, lod, {"caja": PODIO, "e": e, "pb": 5.6, "pisos": 1, "alto": 4.4, "crujia": 5.4, "vano": 3.6, "dintel": 3.4,
		"hoja": "corrediza", "perfil": Remates.SENCILLA, "tienda": false})
	Kit.cuerpo(f, lod, {"caja": TORRE, "e": e, "y0": 9.6, "pisos": 13, "alto": 3.4, "crujia": 6.2, "vano": 2.4, "dintel": 2.7,
		"hoja": "corrediza", "pretil": 0.2, "perfil": Remates.SENCILLA, "ocultas": [C.FRENTE]})
	_curva(f, lod)
	if lod > 0:
		return
	Kit.equipos(f, TORRE, 53.6, CLARO)
	_portico(f)
	_plaza(f)


static func build_boxes() -> PackedFloat32Array:
	var out := Kit.caja(PODIO, 11.0)
	out.append_array(Kit.caja([TORRE[0], TORRE[1], TORRE[2], -10.0], 54.0))
	out.append_array(Kit.caja([-22.0, 22.0, -10.0, -4.0], 54.0))
	out.append_array(Kit.caja([-7.0, 7.0, 34.0, 48.0], 0.7))
	return out


## Punto de la fachada curva: arco que sale 11 m al centro.
static func _punto(k: float) -> Vector3:
	var x := lerpf(TORRE[0], TORRE[1], k)
	return Vector3(x, 0.0, TORRE[3] + 11.0 * (1.0 - pow(x / 34.0, 2.0)))


## Muro cortina: vidrio por tramo, losas de entrepiso y varas en cada quiebre.
static func _curva(f: F, lod: int) -> void:
	var n := ARISTAS if lod == 0 else 6 if lod == 1 else 2
	var techo := PackedVector2Array()
	for i in n:
		var a := _punto(float(i) / n)
		var b := _punto(float(i + 1) / n)
		techo.append(Vector2(a.x, a.z))
		if lod > 0:
			f.paint(F.Layer.SMOOTH, VIDRIO, F.Mode.FACADE, 32, 70)
			f.ambient(0.9, 1.0)
			f.quad(a + Vector3.UP * 9.8, b + Vector3.UP * 9.8, b + Vector3.UP * ALTO, a + Vector3.UP * ALTO)
			continue
		for k in NIVELES:
			var y := 9.8 + k * (ALTO - 9.8) / NIVELES
			f.paint(F.Layer.SMOOTH, VIDRIO.lightened(0.06 * ((i * 7 + k * 3) % 4)), F.Mode.GLASS, (i * 31 + k * 57) % 256, 255 if (i * 5 + k * 11) % 7 < 2 else 0)
			f.quad(a + Vector3.UP * y, b + Vector3.UP * y, b + Vector3.UP * (y + 3.69), a + Vector3.UP * (y + 3.69))
			f.paint(F.Layer.SMOOTH, Color(0.75, 0.78, 0.8), F.Mode.METAL, 120, 110)
			f.beam(a + Vector3.UP * y, b + Vector3.UP * y, 0.5, 0.34)
		f.beam(a + Vector3.UP * 9.8, a + Vector3.UP * (ALTO + 0.6), 0.22, 0.4, Vector3.BACK)
	var fin := _punto(1.0)
	techo.append(Vector2(fin.x, fin.z))
	f.paint(F.Layer.CONCRETE, Color(0.8, 0.77, 0.7))
	f.ambient(0.9, 0.9)
	techo.reverse()
	var losa := PackedVector2Array([Vector2(TORRE[0], TORRE[3] - 1.0), Vector2(TORRE[1], TORRE[3] - 1.0)])
	losa.append_array(techo)
	losa.reverse()
	f.prism(losa, ALTO, ALTO + 0.9)


static func _portico(f: F) -> void:
	C.pinta(f, CLARO)
	f.ambient(0.6, 1.0)
	f.box(Vector3(0.0, 9.2, 18.5), Vector3(34.0, 1.4, 9.4), "")
	for i in 6:
		f.lathe(Vector3(-15.0 + i * 6.0, 0.1, 21.8), PackedVector2Array([Vector2(0.7, 0.0), Vector2(0.7, 0.4), Vector2(0.5, 0.5), Vector2(0.45, 8.0), Vector2(0.72, 8.5)]), 12)
	Kit.texto(f, Vector3(0.0, 8.85, 23.24), 0.0, "EL PASO COUNTY COURTHOUSE", 0.8, Kit.BRONCE)


## Plaza de acceso: despiece de losas, jardineras, fuente y astas sin insignias.
static func _plaza(f: F) -> void:
	Kit.suelo(f, [-51.0, 51.0, 14.0, 66.0], 0.165, F.Layer.ASHLAR, Color(0.86, 0.76, 0.66))
	for i in 5:
		Kit.suelo(f, [-51.0 + i * 24.0, -49.6 + i * 24.0, 14.0, 66.0], 0.175, F.Layer.CONCRETE, Color(0.6, 0.5, 0.44))
	for x: float in [-36.0, -23.0, 23.0, 36.0]:
		for z: float in [31.0, 50.0]:
			f.paint(F.Layer.CONCRETE, Color(0.8, 0.75, 0.68))
			f.box(Vector3(x, 0.45, z), Vector3(9.0, 0.6, 9.0), "bt")
			Kit.suelo(f, [x - 4.5, x + 4.5, z - 4.5, z + 4.5], 0.74, F.Layer.DIRT, Color(0.4, 0.46, 0.26))
	C.pinta(f, Kit.PIEDRA)
	f.ambient(0.7, 1.0)
	f.lathe(Vector3(0.0, 0.15, 41.0), PackedVector2Array([Vector2(7.0, 0.0), Vector2(7.0, 0.6), Vector2(6.4, 0.6), Vector2(6.4, 0.35)]), 20)
	f.paint(F.Layer.SMOOTH, Color(0.2, 0.42, 0.48), F.Mode.METAL, 60, 20)
	f.lathe(Vector3(0.0, 0.15, 41.0), PackedVector2Array([Vector2(6.4, 0.4), Vector2(0.0, 0.42)]), 20)
	C.pinta(f, Kit.PIEDRA)
	f.lathe(Vector3(0.0, 0.15, 41.0), PackedVector2Array([Vector2(0.8, 0.0), Vector2(0.5, 1.6), Vector2(2.2, 2.0), Vector2(2.2, 2.2), Vector2(0.3, 2.1), Vector2(0.3, 3.0), Vector2(0.0, 3.2)]), 12)


static func anchors() -> Dictionary:
	var out := PackedFloat32Array()
	for x: float in [-36.0, -23.0, 23.0, 36.0]:
		out.append_array([x, 31.0, x, x, 50.0, x + 1.0])
	return {&"arbol": out, &"banca": PackedFloat32Array([-10.0, 41.0, PI * 0.5, 10.0, 41.0, -PI * 0.5])}
