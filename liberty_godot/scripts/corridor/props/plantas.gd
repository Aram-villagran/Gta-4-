extends RefCounted
## Matorral del desierto chihuahuense, hasta 60 vértices por planta. Origen al ras del
## suelo, con la raíz un poco hundida para que no flote en las lomas.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")
const RAIZ := Vector3(0.0, -0.12, 0.0)


## Ocotillo: varas que salen de un mismo pie y rematan en flor roja. 3.6 m.
static func ocotillo(forge: Forge, lod: int) -> void:
	forge.ambient(0.6, 1.0)
	var total := 6 if lod == 0 else 4
	for i: int in total:
		var angle := TAU * i / total + Hojas.ruido(i) * 0.7
		var abre := 0.55 + 0.75 * Hojas.ruido(i + 5.0)
		var alto := 2.7 + 0.9 * Hojas.ruido(i + 11.0)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var medio := out * abre * 0.45 + Vector3.UP * alto * 0.5
		var punta := out * abre + Vector3.UP * alto
		forge.paint(Forge.Layer.SMOOTH, Color(0.40, 0.44, 0.28))
		if lod > 0:
			Hojas.hoja(forge, RAIZ, punta, 0.10, RAIZ)
			continue
		Hojas.vara(forge, PackedVector3Array([RAIZ + out * 0.08, medio, punta]), PackedFloat32Array([0.035, 0.03, 0.0]), 3)
		if i % 7 < 3:
			forge.paint(Forge.Layer.SMOOTH, Color(0.80, 0.20, 0.10))
			Hojas.hoja(forge, punta - Vector3.UP * 0.04, punta + (out * 0.3 + Vector3.UP) * 0.28, 0.10, punta - Vector3.UP)


## Nopal: pencas ovaladas encajadas una sobre otra. 1.5 m.
static func nopal(forge: Forge, lod: int) -> void:
	const PENCAS: Array[Array] = [[0.0, -0.1, 0.0, 0.0, 0.0, 0.62], [0.13, 0.34, 0.02, 0.5, 0.5, 0.5], [-0.13, 0.33, 0.0, -0.6, -0.3, 0.52],
		[0.0, 0.46, 0.0, -0.05, 1.2, 0.5], [0.32, 0.72, 0.06, 0.25, 0.9, 0.4], [-0.36, 0.70, -0.04, -0.2, 0.3, 0.42]]
	for i: int in 6 if lod == 0 else 3:
		var p: Array = PENCAS[i]
		var tono := 0.9 + 0.2 * Hojas.ruido(i)
		forge.paint(Forge.Layer.SMOOTH, Color(0.36 * tono, 0.50 * tono, 0.30 * tono))
		_penca(forge, Vector3(p[0], p[1], p[2]), Basis(Vector3.UP, p[4]) * Basis(Vector3.BACK, -p[3]), p[5], 7 if lod == 0 else 4)


## Lenteja con un lomo por lado: comparte la orilla y así lleva grueso con pocos vértices.
static func _penca(forge: Forge, pie: Vector3, marco: Basis, largo: float, lados: int) -> void:
	var base := forge.vertex_count()
	for cara: float in [1.0, -1.0]:
		Hojas.punto(forge, pie + marco * Vector3(0.0, largo * 0.55, 0.045 * cara), marco.z * cara + Vector3.UP * 0.3, Vector2(0.0, -0.5), 1.0)
	for i: int in lados:
		var angle := TAU * i / lados - PI * 0.5
		var orilla := Vector3(cos(angle) * largo * 0.34, largo * (0.5 + 0.5 * sin(angle)), 0.0)
		Hojas.punto(forge, pie + marco * orilla, marco * Vector3(cos(angle), sin(angle), 0.0) + Vector3.UP * 0.3, Vector2(orilla.x, -orilla.y), 0.75)
	for i: int in lados:
		var a := base + 2 + i
		var b := base + 2 + (i + 1) % lados
		forge._indices.append_array([base, b, a, base + 1, a, b])


## Yuca: tronco corto con roseta de dagas y barba seca. 2.3 m.
static func yuca(forge: Forge, lod: int) -> void:
	var cabeza := Vector3(0.05, 1.35, 0.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.47, 0.39, 0.29)).ambient(0.5, 0.8)
	Hojas.vara(forge, PackedVector3Array([RAIZ, cabeza]), PackedFloat32Array([0.12, 0.09]), 4 if lod == 0 else 3)
	var total := 17 if lod == 0 else 6
	for i: int in total:
		var dir := Hojas.rumbo(i, total, -0.55)
		var seca := dir.y < -0.2
		forge.paint(Forge.Layer.SMOOTH, Color(0.62, 0.53, 0.35) if seca else Color(0.45, 0.54, 0.33) * lerpf(0.85, 1.15, Hojas.ruido(i)))
		var lado := dir.cross(Vector3.UP).normalized() * (0.09 if lod == 0 else 0.13)
		var punta := cabeza + dir * (0.6 if seca else 0.92)
		Hojas.abanico(forge, PackedVector3Array([cabeza + lado, cabeza - lado, punta]), cabeza - Vector3.UP * 0.5, 0.6)


## Gobernadora: varas abiertas en copa con manchones de hoja menuda. 1.3 m.
static func gobernadora(forge: Forge, lod: int) -> void:
	var total := 13 if lod == 0 else 5
	for i: int in total:
		var dir := Hojas.rumbo(i, total, 0.12)
		var largo := 0.95 + 0.4 * Hojas.ruido(i + 2.0)
		var tono := lerpf(0.75, 1.15, Hojas.ruido(i + 21.0))
		forge.paint(Forge.Layer.SMOOTH, Color(0.46 * tono, 0.50 * tono, 0.24 * tono))
		Hojas.hoja(forge, RAIZ + dir * 0.1, dir * largo, 0.34 if lod == 0 else 0.6, Vector3(0.0, -0.2, 0.0), Hojas.ruido(i) * PI)
