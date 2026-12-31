extends RefCounted
## Los mismos predios vistos de lejos: un paño FACADE por cara con crujías exactas, azotea
## con el vuelo de la cornisa y costados solo donde el vecino es más bajo.

const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const NIVEL := 3.4


static func predio(f: F, lote: Dictionary) -> void:
	if not lote.has("e"):
		return
	var l := Casco.retira(lote)
	var h: float = l["h"]
	var e: Dictionary = l["e"]
	for cara: Array in Casco.calles(l):
		f.xf = cara[0]
		vanos(f, e["muro"], cara[1], h - 0.7)
		C.pinta(f, e["adorno"])
		f.ambient(0.8, 1.0)
		f.quad(Vector3(-0.3 * cara[3], h - 0.75, 0.02), Vector3(cara[1] + 0.3 * cara[4], h - 0.75, 0.02),
			Vector3(cara[1] + 0.4 * cara[4], h, 0.4), Vector3(-0.4 * cara[3], h, 0.4))
	f.xf = l["xf"]
	f.paint(F.Layer.CONCRETE, Color(0.62, 0.6, 0.56))
	f.ambient(0.9, 0.9)
	C.encima(f, 0.0, l["ancho"], h, -l["fondo"], 0.4)
	if l.has("cumbre"):
		Kit.faldon(f, [0.0, l["ancho"], -l["fondo"], 0.0], h + 0.02, l["cumbre"], 0.5, l["teja"])
	_costado(f, l, C.DERECHA, l["vec_der"], l["esq_der"])
	_costado(f, l, C.IZQUIERDA, l["vec_izq"], l["esq_izq"])
	f.xf = C.cara(l["xf"], l["ancho"], l["fondo"], C.ATRAS)
	if l["tipo"] in [&"torre", &"ladrillo"]:
		vanos(f, l["e"]["muro"], l["ancho"], h)
	else:
		C.pinta(f, l["e"]["ciego"])
		f.ambient(0.7, 1.0)
		C.pano(f, 0.0, l["ancho"], 0.0, h, 0.0)
	f.xf = Transform3D.IDENTITY


## Paño con vanos analíticos: el ancho y la altura se dividen en crujías y pisos enteros.
static func vanos(f: F, m: Array, ancho: float, alto: float) -> void:
	var pisos := maxi(1, roundi(alto / NIVEL))
	var n := maxi(1, roundi(ancho / 3.2))
	f.paint(m[0], m[1], F.Mode.FACADE, 32, 52)
	f.ambient(0.8, 1.0)
	f.quad_uv([Vector3.ZERO, Vector3(ancho, 0.0, 0.0), Vector3(ancho, alto, 0.0), Vector3(0.0, alto, 0.0)] as Array[Vector3],
		[Vector2.ZERO, Vector2(n * 3.2, 0.0), Vector2(n * 3.2, -pisos * NIVEL), Vector2(0.0, -pisos * NIVEL)] as Array[Vector2])


static func _costado(f: F, l: Dictionary, lado: int, vecino: Array, esquina: bool) -> void:
	if esquina or vecino[0] > l["h"] - 1.2:
		return
	var antes := f.xf
	f.xf = C.cara(l["xf"], l["ancho"], l["fondo"], lado)
	C.pinta(f, l["e"]["ciego"])
	f.ambient(0.85, 1.0)
	if l["tipo"] == &"torre":
		vanos(f, l["e"]["muro"], l["fondo"], l["h"])
	else:
		C.pano(f, 0.0, l["fondo"], maxf(vecino[0] - 0.5, 0.0), l["h"], 0.0)
	f.xf = antes


## A más de un kilómetro: cada lado de la manzana es un volumen con vanos.
static func tira(f: F, tramo: Dictionary, alto: float, m: Array) -> void:
	f.xf = tramo["xf"]
	vanos(f, m, tramo["largo"], alto)
	f.paint(F.Layer.CONCRETE, Color(0.62, 0.58, 0.52))
	C.encima(f, 0.0, tramo["largo"], alto, -tramo["fondo"], 0.0)
	f.xf = Transform3D.IDENTITY
