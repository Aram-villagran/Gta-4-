extends RefCounted
## Palacio Municipal frente a la Plaza de Armas: cantera, tres pisos y mansardas de pizarra
## en las esquinas y al centro. Mira al oriente; aquí el frente es +Z (la pieza va girada).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const PIZARRA := Color(0.34, 0.37, 0.42)
const D := {
	"ancho": 132.0, "fondo": 74.0, "crujia": 7.6, "crujia_atras": 11.0, "patio": Vector2(70.0, 30.0), "paso": true,
	"pisos": [
		{"alto": 5.8, "tipo": &"arco", "r": 1.6, "arranque": 3.1},
		{"alto": 5.0, "tipo": &"balcon", "vano": 1.8, "antepecho": 0.15, "dintel": 3.4},
		{"alto": 4.4, "tipo": &"balcon", "vano": 1.8, "antepecho": 0.75, "dintel": 3.1},
	],
}
## Mansardas: x, medio ancho, alto.
const TECHOS: Array[Vector3] = [Vector3(-58.5, 7.5, 5.2), Vector3(0, 12.0, 7.4), Vector3(58.5, 7.5, 5.2)]


static func build(f: F, lod: int) -> void:
	var base := f.xf
	var e := Fachada.estilo([F.Layer.ASHLAR, Color(0.99, 0.90, 0.80)], [F.Layer.SMOOTH, Color(0.99, 0.91, 0.82)], Color(0.22, 0.15, 0.10), Color(0.28, 0.17, 0.10))
	if lod < 2:
		Plaza.piso(f, Rect2(-69.0, -42.0, 138.0, 84.0), lod, 9.0)
	Palacio.edificio(f, base, D, e, lod)
	f.xf = base
	for t in TECHOS:
		_mansarda(f, t, e, lod)
	if lod == 0:
		for x: float in [-22.0, 0.0, 22.0]:
			Plaza.jardinera(f, Rect2(x - 7.0, -7.0, 14.0, 14.0), 0)


## Techo de mansarda con bajo inclinado, buhardas de medio punto y crestería de hierro.
static func _mansarda(f: F, t: Vector3, e: Dictionary, lod: int) -> void:
	var y := Palacio.altura(D) + 0.3
	var c := Vector3(t.x, y, 29.0)
	f.paint(F.Layer.CONCRETE, PIZARRA)
	f.ambient(0.8, 1.0)
	Kit.frustum(f, c, Vector2(t.y, 7.6), Vector2(t.y - 1.7, 5.9), t.z, true)
	Kit.carved(f)
	Kit.moulding(f, Vector2(c.x, c.z), Vector2(t.y - 1.7, 5.9), PackedVector2Array([Vector2(0, y + t.z - 0.1), Vector2(0.3, y + t.z + 0.1), Vector2(0.3, y + t.z + 0.35), Vector2(0, y + t.z + 0.4)]))
	if lod > 0:
		return
	var n := 3 if t.y > 9.0 else 1
	for i in n:
		var x := t.x + (i - (n - 1) * 0.5) * 6.4
		C.pinta(f, e["adorno"])
		f.box(Vector3(x, y + 2.0, 35.6), Vector3(2.5, 3.0, 2.2), "b")
		Kit.frustum(f, Vector3(x, y + 3.5, 35.6), Vector2(1.5, 1.3), Vector2(0.3, 1.1), 0.9, true)
		f.paint(F.Layer.SMOOTH, Color(0.5, 0.62, 0.68), F.Mode.GLASS, i * 60 + 9, 0)
		C.pano(f, x - 0.75, x + 0.75, y + 1.0, y + 3.1, 36.73)
	Kit.iron(f)
	var a := Vector2(t.y - 1.9, 5.7)
	var alto := y + t.z + 1.2
	Kit.moulding(f, Vector2(c.x, c.z), a, PackedVector2Array([Vector2(0, alto - 0.08), Vector2(0.05, alto - 0.08), Vector2(0.05, alto), Vector2(0, alto)]))
	for i in 9:
		var x := t.x + lerpf(-a.x, a.x, i / 8.0)
		f.box(Vector3(x, alto - 0.35, c.z + a.y), Vector3(0.06, 1.0, 0.06), "tb")


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	Palacio.cajas(out, Vector2.ZERO, D)
	Palacio.caja(out, Vector3.ZERO, Vector3(138.0, 0.34, 84.0))
	return out
