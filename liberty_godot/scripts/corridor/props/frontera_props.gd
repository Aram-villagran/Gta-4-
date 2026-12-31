extends RefCounted
## Piezas repetidas de la línea y de las calles de El Paso: tramo de valla, torre de luz,
## poste de madera, parquímetro, carrizo y autos detenidos. El frente mira a +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")
const Solidos := preload("res://scripts/corridor/props/solidos.gd")

const OXIDO := Color(0.36, 0.23, 0.16)
const TRAMO := 5.0
const ALTO := 5.5
const POSTES := 14
const VIDRIO := Color(0.10, 0.14, 0.17)
const LLANTA := Color(0.05, 0.05, 0.05)
const LUZ := Color(1.0, 0.94, 0.80)
## Costado del auto como lista de x, y: cofre, parabrisas, toldo y cajuela.
const SEDAN: Array[Vector2] = [Vector2(-2.2, 0.35), Vector2(2.2, 0.35), Vector2(2.25, 0.72), Vector2(1.1, 0.95), Vector2(-1.65, 0.98), Vector2(-2.25, 0.85)]
const CAMIONETA: Array[Vector2] = [Vector2(-2.6, 0.5), Vector2(2.6, 0.5), Vector2(2.65, 1.0), Vector2(1.35, 1.18), Vector2(-2.6, 1.18)]
const VAN: Array[Vector2] = [Vector2(-2.4, 0.42), Vector2(2.4, 0.42), Vector2(2.45, 0.9), Vector2(1.6, 1.12), Vector2(-2.4, 1.12)]


## Tramo de 5 m de postes de acero con placa lisa arriba.
static func valla_tramo(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, OXIDO, Forge.Mode.METAL, 40, 205).ambient(0.6, 1.0)
	var n := POSTES if lod == 0 else 7
	var ancho := 0.17 if lod == 0 else 0.36
	for i: int in n:
		forge.box(Vector3((i + 0.5) * TRAMO / n - TRAMO * 0.5, 2.35, 0.0), Vector3(ancho, 4.7, 0.17), "tb" if lod == 0 else "tbew")
	forge.paint(Forge.Layer.SMOOTH, OXIDO.lightened(0.10), Forge.Mode.METAL, 40, 190)
	forge.box(Vector3(0.0, 5.0, 0.0), Vector3(TRAMO, 1.0, 0.10), "ew" if lod == 0 else "btew")
	if lod == 0:
		forge.box(Vector3(0.0, 0.14, 0.0), Vector3(TRAMO, 0.28, 0.5), "bew")


## Torre de 14 m con reflectores hacia el cauce y dos cámaras.
static func torre_luz(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.56, 0.58, 0.60), Forge.Mode.METAL, 110, 140).ambient(0.7, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 14.0, 0.0)]), PackedFloat32Array([0.24, 0.12]), 6 if lod == 0 else 3)
	forge.beam(Vector3(-1.5, 13.7, 0.0), Vector3(1.5, 13.7, 0.0), 0.16, 0.16)
	for i: int in 4:
		var p := Vector3(-1.35 + i * 0.9, 14.0, 0.12)
		forge.paint(Forge.Layer.SMOOTH, Color(0.24, 0.26, 0.27), Forge.Mode.METAL, 60, 150)
		forge.box(p, Vector3(0.62, 0.46, 0.30), "s")
		forge.paint(Forge.Layer.SMOOTH, LUZ, Forge.Mode.LAMP, 0, 90)
		forge.quad(p + Vector3(-0.31, -0.23, 0.15), p + Vector3(0.31, -0.23, 0.15), p + Vector3(0.31, 0.23, 0.15), p + Vector3(-0.31, 0.23, 0.15))
	if lod > 0:
		return
	forge.paint(Forge.Layer.CONCRETE, Color(0.8, 0.79, 0.75))
	forge.box(Vector3(0.0, 0.3, 0.0), Vector3(0.9, 0.6, 0.9), "b")
	forge.paint(Forge.Layer.SMOOTH, Color(0.88, 0.89, 0.89), Forge.Mode.METAL, 20, 120)
	forge.box(Vector3(0.0, 1.7, 0.34), Vector3(0.55, 0.9, 0.35), "")
	for x: float in [-0.7, 0.7]:
		forge.box(Vector3(x, 11.4, 0.4), Vector3(0.18, 0.18, 0.55), "")
		forge.beam(Vector3(0.0, 11.2, 0.0), Vector3(x, 11.2, 0.3), 0.06, 0.06)


## Poste de madera con cruceta, aisladores, transformador y brazo de luz.
static func poste_us(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.DIRT, Color(0.42, 0.30, 0.22)).ambient(0.7, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 11.5, 0.0)]), PackedFloat32Array([0.18, 0.11]), 5 if lod == 0 else 3)
	for y: float in [10.9, 9.7]:
		forge.beam(Vector3(0.14, y, -1.25), Vector3(0.14, y, 1.25), 0.10, 0.12)
	forge.paint(Forge.Layer.SMOOTH, Color(0.60, 0.63, 0.64), Forge.Mode.METAL, 60, 150)
	forge.lathe(Vector3(-0.42, 0.0, 0.0), PackedVector2Array([Vector2(0.0, 7.9), Vector2(0.27, 7.95), Vector2(0.27, 8.9), Vector2(0.0, 9.0)]), 7 if lod == 0 else 4)
	if lod > 0:
		return
	forge.paint(Forge.Layer.SMOOTH, Color(0.30, 0.42, 0.40))
	for y: float in [10.97, 9.77]:
		for z: float in [-1.1, -0.5, 0.5, 1.1]:
			forge.box(Vector3(0.14, y + 0.09, z), Vector3(0.09, 0.18, 0.09), "b")


## Parquímetro de poste con cabeza redonda y carátula.
static func parquimetro(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.42, 0.45, 0.47), Forge.Mode.METAL, 110, 120).ambient(0.7, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 1.12, 0.0)]), PackedFloat32Array([0.035, 0.035]), 5 if lod == 0 else 3)
	var domo: Array[Vector2] = [Vector2(-0.07, 1.10), Vector2(0.07, 1.10), Vector2(0.11, 1.34), Vector2(0.06, 1.47), Vector2(-0.06, 1.47), Vector2(-0.11, 1.34)]
	Solidos.perfil(forge, PackedVector2Array(domo), -0.10, 0.10)
	if lod > 0:
		return
	for lado: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.SMOOTH, VIDRIO, Forge.Mode.GLASS)
		Solidos.disco(forge, Vector3(0.0, 1.36, 0.115 * lado), 0.065, 8, lado)


## Mata de carrizo de ribera, de 2.4 m.
static func carrizo(forge: Forge, lod: int) -> void:
	var n := 13 if lod == 0 else 5
	for i: int in n:
		var a := i * 2.4
		var pie := Vector3(cos(a), 0.0, sin(a)) * (0.15 + 0.55 * fposmod(i * 0.37, 1.0))
		var punta := pie * 1.9 + Vector3.UP * lerpf(1.5, 2.5, fposmod(i * 0.61, 1.0))
		forge.paint(Forge.Layer.SMOOTH, Color(0.34, 0.44, 0.16).lerp(Color(0.66, 0.60, 0.30), fposmod(i * 0.43, 1.0)))
		Hojas.hoja(forge, pie, punta, 0.16 if lod == 0 else 0.34, Vector3(0.0, 0.4, 0.0), a)


static func auto_sedan(forge: Forge, lod: int) -> void:
	_auto(forge, lod, SEDAN, Vector4(-1.45, 0.75, 1.42, 0.62), Color(0.78, 0.79, 0.80))


static func auto_camioneta(forge: Forge, lod: int) -> void:
	_auto(forge, lod, CAMIONETA, Vector4(-0.65, 1.2, 1.85, 0.5), Color(0.50, 0.10, 0.08))
	if lod == 0:
		forge.paint(Forge.Layer.SMOOTH, Color(0.09, 0.09, 0.10))
		forge.quad(Vector3(0.82, 1.19, 2.5), Vector3(0.82, 1.19, 0.8), Vector3(-0.82, 1.19, 0.8), Vector3(-0.82, 1.19, 2.5))


static func auto_van(forge: Forge, lod: int) -> void:
	_auto(forge, lod, VAN, Vector4(-2.25, 1.45, 1.72, 0.35), Color(0.16, 0.24, 0.36))


## El auto mira a -Z. `casa`: inicio, fin y alto del toldo, y cuánto se inclina el parabrisas.
static func _auto(forge: Forge, lod: int, costado: Array[Vector2], casa: Vector4, color: Color) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 90, 80).ambient(0.6, 1.0)
	var previo := forge.xf
	forge.xf = previo * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	_corrido(forge, costado, 0.88)
	var base := (costado[-2] as Vector2).y if costado.size() == 5 else 0.93
	var corte: Array[Vector2] = [Vector2(casa.x, base), Vector2(casa.y, base), Vector2(casa.y - casa.w, casa.z), Vector2(casa.x + casa.w * 0.6, casa.z)]
	forge.paint(Forge.Layer.SMOOTH, VIDRIO, Forge.Mode.GLASS)
	_corrido(forge, corte, 0.74)
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 90, 80)
	forge.box(Vector3((corte[2].x + corte[3].x) * 0.5, casa.z + 0.02, 0.0), Vector3(corte[2].x - corte[3].x + 0.1, 0.07, 1.5), "b" if lod == 0 else "bnsew")
	forge.xf = previo
	_rodaje(forge, lod, costado)


## Extruye el perfil x, y a lo ancho del auto.
static func _corrido(forge: Forge, perfil: Array[Vector2], medio: float) -> void:
	var n := perfil.size()
	for i: int in n:
		var a := perfil[i]
		var b := perfil[(i + 1) % n]
		forge.quad(Vector3(a.x, a.y, medio), Vector3(a.x, a.y, -medio), Vector3(b.x, b.y, -medio), Vector3(b.x, b.y, medio))
	for i: int in range(1, n - 1):
		forge.tri(Vector3(perfil[0].x, perfil[0].y, medio), Vector3(perfil[i].x, perfil[i].y, medio), Vector3(perfil[i + 1].x, perfil[i + 1].y, medio))
		forge.tri(Vector3(perfil[0].x, perfil[0].y, -medio), Vector3(perfil[i + 1].x, perfil[i + 1].y, -medio), Vector3(perfil[i].x, perfil[i].y, -medio))


static func _rodaje(forge: Forge, lod: int, costado: Array[Vector2]) -> void:
	var punta := costado[1].x + 0.03
	forge.paint(Forge.Layer.SMOOTH, LLANTA)
	for x: float in [-0.86, 0.86]:
		for z: float in [-1.4, 1.4]:
			var eje := signf(x)
			if lod > 0:
				forge.box(Vector3(x, 0.33, z), Vector3(0.12, 0.6, 0.6), "tbns")
				continue
			_llanta(forge, Vector3(x, 0.33, z), eje)
	for x: float in [-0.62, 0.62]:
		forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.90))
		forge.box(Vector3(x, 0.68, -punta), Vector3(0.36, 0.14, 0.05), "bew")
		forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.08, 0.05), Forge.Mode.LAMP, 0, 60)
		forge.box(Vector3(x, 0.78, punta), Vector3(0.34, 0.14, 0.05), "bew")


static func _llanta(forge: Forge, c: Vector3, eje: float) -> void:
	var previo := forge.xf
	forge.xf = previo * Transform3D(Basis(Vector3.UP, PI * 0.5 * eje), c)
	forge.paint(Forge.Layer.SMOOTH, LLANTA)
	Solidos.disco(forge, Vector3(0.0, 0.0, 0.10), 0.33, 10)
	forge.paint(Forge.Layer.SMOOTH, Color(0.62, 0.63, 0.65), Forge.Mode.METAL, 150, 90)
	Solidos.disco(forge, Vector3(0.0, 0.0, 0.105), 0.20, 8)
	forge.xf = previo
