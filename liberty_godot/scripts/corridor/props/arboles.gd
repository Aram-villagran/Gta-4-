extends RefCounted
## Árboles de calle y camellón. Origen al pie del tronco.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")

const CORTEZA := Color(0.42, 0.34, 0.27)


## Washingtonia de 10 m: tronco delgado, falda de hojas secas y corona de abanicos.
static func palma(forge: Forge, lod: int) -> void:
	var tronco := PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.7, 0.0), Vector3(0.12, 5.0, 0.05), Vector3(0.05, 9.4, 0.0)])
	var corona := Vector3(0.05, 9.5, 0.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.50, 0.42, 0.33)).ambient(0.55, 0.95)
	if lod > 0:
		Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, corona]), PackedFloat32Array([0.24, 0.16]), 3)
		forge.paint(Forge.Layer.SMOOTH, Color(0.34, 0.44, 0.22))
		for i: int in 7:
			var dir := Vector3(cos(i * 0.9), 0.35 - 0.3 * (i % 2), sin(i * 0.9))
			Hojas.hoja(forge, corona, corona + dir * 1.8, 1.1, corona - Vector3.UP)
		return
	Hojas.vara(forge, tronco, PackedFloat32Array([0.34, 0.22, 0.17, 0.15]), 6)
	forge.paint(Forge.Layer.SMOOTH, Color(0.56, 0.45, 0.30)).ambient(0.5, 0.8)
	forge.lathe(Vector3(0.05, 0.0, 0.0), PackedVector2Array([Vector2(0.30, 7.9), Vector2(0.62, 8.3), Vector2(0.22, 9.4)]), 7)
	forge.ambient(1.0)
	for i: int in 24:
		_abanico(forge, corona, i)


## Hoja de abanico: el pecíolo sale de la corona y las puntas cuelgan.
static func _abanico(forge: Forge, corona: Vector3, i: int) -> void:
	var dir := Hojas.rumbo(i, 24, -0.5)
	var plano := Vector3(dir.x, 0.0, dir.z).normalized()
	var lado := Vector3(-plano.z, 0.0, plano.x)
	var largo := 1.75 + 0.35 * Hojas.ruido(i)
	var medio := corona + dir * largo * 0.62
	var punta := corona + dir * largo + plano * 0.22 + Vector3.DOWN * 0.32
	var tono := lerpf(0.75, 1.1, Hojas.ruido(i + 40.0))
	forge.paint(Forge.Layer.SMOOTH, Color(0.36 * tono, 0.47 * tono, 0.22 * tono))
	Hojas.abanico(forge, PackedVector3Array([corona, medio + lado * 0.55, punta + lado * 0.42, punta + plano * 0.12, punta - lado * 0.42, medio - lado * 0.55]),
		corona - Vector3.UP * 0.6, 0.5)


## Mezquite: tronco corto que se abre y copa ancha, rala y aplanada. 4.6 m.
static func mezquite(forge: Forge, lod: int) -> void:
	_arbol(forge, lod, Color(0.44, 0.53, 0.28), 1.35, [
		[Vector3(1.05, 3.1, 0.35), Vector3(1.35, 0.85, 1.2)], [Vector3(-0.95, 3.35, 0.65), Vector3(1.3, 0.85, 1.15)],
		[Vector3(0.05, 3.75, -0.7), Vector3(1.45, 0.8, 1.25)]], 34, 0.62)


## Encino de banqueta: tronco recto y copa cerrada de verde oscuro. 6.4 m.
static func encino_urbano(forge: Forge, lod: int) -> void:
	_arbol(forge, lod, Color(0.29, 0.41, 0.20), 2.5, [
		[Vector3(0.45, 4.0, 0.3), Vector3(1.35, 1.25, 1.3)], [Vector3(-0.55, 4.3, 0.1), Vector3(1.3, 1.25, 1.3)],
		[Vector3(0.1, 5.2, -0.3), Vector3(1.15, 1.2, 1.15)]], 34, 0.6)


## Tronco hasta la horqueta, una rama por masa de follaje y hojas sueltas alrededor.
static func _arbol(forge: Forge, lod: int, verde: Color, horqueta: float, masas: Array, sueltas: int, talla: float) -> void:
	var nudo := Vector3(0.06, horqueta, -0.03)
	forge.paint(Forge.Layer.SMOOTH, CORTEZA).ambient(0.55, 0.85)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.35, 0.0), nudo]), PackedFloat32Array([0.24, 0.15, 0.12]), 5 if lod == 0 else 3)
	for masa: Array in masas:
		if lod == 0:
			forge.paint(Forge.Layer.SMOOTH, CORTEZA)
			Hojas.vara(forge, PackedVector3Array([nudo, masa[0]]), PackedFloat32Array([0.10, 0.05]), 3)
		forge.paint(Forge.Layer.SMOOTH, verde * 0.86)
		Hojas.copa(forge, masa[0], masa[1], horqueta + (masa[0] as Vector3).x)
	if lod > 0:
		return
	for i: int in sueltas:
		var masa: Array = masas[i % masas.size()]
		var centro: Vector3 = masa[0]
		var dir := Hojas.rumbo(i, sueltas, -0.35)
		var raiz := centro + dir * (masa[1] as Vector3) * 0.72
		var lateral := dir.cross(Vector3.UP).normalized() * (Hojas.ruido(i) - 0.5)
		var tono := lerpf(0.88, 1.3, Hojas.ruido(i + 9.0))
		forge.paint(Forge.Layer.SMOOTH, Color(verde.r * tono, verde.g * tono, verde.b * tono))
		Hojas.hoja(forge, raiz, raiz + (dir + lateral + Vector3.UP * 0.25) * talla * 1.25, talla * 1.3, centro - Vector3.UP * 0.4, Hojas.ruido(i + 3.0) * PI)
