extends RefCounted
## Tramo del acueducto colonial de Chihuahua: arcos de medio punto en mampostería, con
## tajamares y caño arriba, cruzando un parque lineal con andador y bancas.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const LOTE := Rect2(-100.5, -67.0, 205.0, 134.5)
const ARCOS := 17
const CRUJIA := 11.2
const RADIO := 3.9
const ARRANQUE := 5.2
const ALTO := 10.6
const GRUESO := 2.0
const JARDIN: Array[Rect2] = [
	Rect2(-94, -60, 58, 40), Rect2(-28, -60, 58, 40), Rect2(38, -60, 58, 40),
	Rect2(-94, 20, 58, 40), Rect2(-28, 20, 58, 40), Rect2(38, 20, 58, 40),
]


static func build(f: F, lod: int) -> void:
	if lod < 2:
		Plaza.piso(f, LOTE, lod, 11.0)
		for r in JARDIN:
			Plaza.jardinera(f, r, lod)
	var base := f.xf
	f.paint(F.Layer.ASHLAR, Color(0.92, 0.76, 0.62))
	f.ambient(0.65, 1.0)
	if lod >= 2:
		f.box(Vector3(0, ALTO * 0.75, 0), Vector3(ARCOS * CRUJIA, ALTO * 0.5, GRUESO), "b")
		return
	for i in ARCOS:
		f.xf = base * Transform3D(Basis.IDENTITY, Vector3((i - (ARCOS - 1) * 0.5) * CRUJIA, 0, 0))
		_arco(f, i, lod)
	f.xf = base
	_cano(f, lod)


static func _arco(f: F, i: int, lod: int) -> void:
	var m := CRUJIA * 0.5
	var z := GRUESO * 0.5
	var n := 10 if lod == 0 else 5
	f.paint(F.Layer.ASHLAR, Color(0.92, 0.76, 0.62).darkened(0.05 * (i * 7 % 3)))
	f.ambient(0.65, 1.0)
	Kit.arch_wall(f, -m, m, 0.17, ALTO, RADIO, ARRANQUE, n, z)
	Kit.arch_wall(f, m, -m, 0.17, ALTO, RADIO, ARRANQUE, n, -z)
	f.ambient(0.5, 0.75)
	Kit.arch_sweep(f, 0.17, ARRANQUE, PackedVector2Array([Vector2(RADIO, -z), Vector2(RADIO, z)]), n)
	if lod > 0:
		return
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	for s: float in [-1.0, 1.0]:
		Kit.arch_sweep(f, ARRANQUE, ARRANQUE, PackedVector2Array([Vector2(RADIO, z), Vector2(RADIO, z + 0.1), Vector2(RADIO + 0.6, z + 0.1), Vector2(RADIO + 0.6, z)]), n)
		f.xf = f.xf * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	# Pilar: basa, tajamares y línea de impostas.
	f.paint(F.Layer.ASHLAR, Color(0.82, 0.66, 0.54))
	var centro := Vector2(-m, 0)
	Kit.moulding(f, centro, Vector2(m - RADIO, z), PackedVector2Array([Vector2(0.45, 0.17), Vector2(0.45, 1.1), Vector2(0, 1.5)]))
	Kit.carved(f)
	Kit.moulding(f, centro, Vector2(m - RADIO, z), PackedVector2Array([Vector2(0, ARRANQUE - 0.3), Vector2(0.18, ARRANQUE - 0.2), Vector2(0.18, ARRANQUE), Vector2(0, ARRANQUE + 0.05)]))


## Cornisa, pretiles del caño y extremos en rampa, como quedó al paso de la calle.
static func _cano(f: F, lod: int) -> void:
	var medio := ARCOS * CRUJIA * 0.5
	Kit.carved(f)
	f.ambient(0.8, 1.0)
	Kit.moulding(f, Vector2.ZERO, Vector2(medio, GRUESO * 0.5), PackedVector2Array([Vector2(0, ALTO - 0.5), Vector2(0.3, ALTO - 0.2), Vector2(0.3, ALTO + 0.1), Vector2(0, ALTO + 0.1), Vector2(0, ALTO + 0.8), Vector2(-0.4, ALTO + 0.8), Vector2(-0.4, ALTO + 0.3)]))
	f.paint(F.Layer.CONCRETE, Color(0.5, 0.46, 0.4))
	Plaza.losa(f, Rect2(-medio + 0.4, -0.6, medio * 2.0 - 0.8, 1.2), ALTO + 0.3)
	f.paint(F.Layer.ASHLAR, Color(0.86, 0.70, 0.57))
	for s: float in [-1.0, 1.0]:
		f.box(Vector3(s * (medio + 1.2), ALTO * 0.5, 0), Vector3(3.0, ALTO + 1.2, 3.4), "b")
		if lod == 0:
			Kit.frustum(f, Vector3(s * (medio + 1.2), ALTO * 0.5 + (ALTO + 1.2) * 0.5, 0), Vector2(1.7, 1.9), Vector2(0.3, 0.4), 1.4, true)


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var arboles := PackedFloat32Array()
	var faroles := PackedFloat32Array()
	var bancas := PackedFloat32Array()
	for r in JARDIN:
		var c := r.get_center()
		for i in 8:
			arboles.append_array([c.x - 24.0 + (i % 4) * 16.0, c.y + (-10.0 if i < 4 else 9.0) + (i % 3) * 2.0, c.x + i])
		for x: float in [-14.0, 14.0]:
			bancas.append_array([c.x + x, c.y - signf(c.y) * 21.2, PI if c.y > 0.0 else 0.0])
			faroles.append_array([c.x + x * 1.8, c.y - signf(c.y) * 22.0, 0.0])
	return {&"arbol": arboles, &"farol": faroles, &"banca": bancas}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var c := LOTE.get_center()
	Palacio.caja(out, Vector3(c.x, 0, c.y), Vector3(LOTE.size.x, 0.34, LOTE.size.y))
	for i in ARCOS + 1:
		Palacio.caja(out, Vector3((i - ARCOS * 0.5) * CRUJIA, 2.6, 0), Vector3(CRUJIA - RADIO * 2.0, 5.2, GRUESO + 0.3))
	Palacio.caja(out, Vector3(0, ALTO, 0), Vector3(ARCOS * CRUJIA, 1.6, GRUESO))
	return out
