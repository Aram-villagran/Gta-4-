extends RefCounted
## Palacio de Gobierno de Chihuahua: tres pisos de cantera con arcos en las cuatro
## fachadas, patio de galerías abierto por el zaguán, y la Plaza Hidalgo al frente (sur).
## Cierra la avenida central: desde la Catedral no se ve la ciudad que sigue al norte.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const FRENTE := 27.0
const D := {
	"ancho": 104.0, "fondo": 54.0, "crujia": 6.1, "patio": Vector2(52.0, 24.0), "paso": true,
	"pisos": [
		{"alto": 6.4, "tipo": &"arco", "r": 1.45, "arranque": 3.7},
		{"alto": 6.0, "tipo": &"arco", "r": 1.25, "arranque": 3.4},
		{"alto": 5.2, "tipo": &"balcon", "vano": 1.7, "antepecho": 0.7, "dintel": 3.7},
	],
}
const JARDIN: Array[Rect2] = [Rect2(-88, 40, 34, 20), Rect2(54, 40, 34, 20), Rect2(-48, 38, 26, 24), Rect2(22, 38, 26, 24)]


static func estilo() -> Dictionary:
	return Fachada.estilo([F.Layer.ASHLAR, Color(1.0, 0.86, 0.78)], [F.Layer.SMOOTH, Color(0.98, 0.84, 0.76)], Color(0.25, 0.17, 0.11), Color(0.33, 0.20, 0.12))


static func build(f: F, lod: int) -> void:
	var e := estilo()
	if lod < 2:
		Plaza.piso(f, Rect2(-94.5, -28.0, 189.0, 100.0), lod, 9.0)
	Palacio.edificio(f, f.xf, D, e, lod)
	_remate(f, e, lod)
	if lod >= 2:
		return
	for r in JARDIN:
		Plaza.jardinera(f, r, lod)
	Plaza.procer(f, Vector3(0, 0, 50), 4.6, lod)
	if lod == 0:
		_patio(f)


## Cuerpo central: frontón partido con reloj y asta, sobre el eje del zaguán.
static func _remate(f: F, e: Dictionary, lod: int) -> void:
	var y := Palacio.altura(D) + Palacio.PRETIL
	C.pinta(f, e["base"])
	f.ambient(0.8, 1.0)
	f.box(Vector3(0, y + 1.6, FRENTE - 1.2), Vector3(9.0, 3.2, 2.2), "b")
	Kit.carved(f)
	Kit.moulding(f, Vector2(0, FRENTE - 1.2), Vector2(4.5, 1.1), PackedVector2Array([Vector2(0, y + 3.0), Vector2(0.4, y + 3.3), Vector2(0.4, y + 3.6), Vector2(-0.6, y + 3.7)]))
	Kit.frustum(f, Vector3(0, y + 3.6, FRENTE - 1.2), Vector2(3.4, 0.9), Vector2(1.4, 0.5), 1.8, true)
	Kit.iron(f)
	f.box(Vector3(0, y + 9.0, FRENTE - 1.2), Vector3(0.14, 7.4, 0.14), "b")
	if lod > 0:
		return
	f.paint(F.Layer.SMOOTH, Color(0.95, 0.93, 0.86))
	Kit.disc(f, Vector2(0, y + 1.7), FRENTE - 0.06, 1.05, 16)
	Kit.iron(f)
	f.box(Vector3(0, y + 2.0, FRENTE - 0.03), Vector3(0.07, 0.75, 0.03), "")
	f.box(Vector3(0.25, y + 1.7, FRENTE - 0.03), Vector3(0.55, 0.07, 0.03), "")
	Kit.carved(f)
	for x: float in [-3.8, 3.8, -51.0, 51.0]:
		Ordenes.pinnacle(f, Vector3(x, y + (3.6 if absf(x) < 9.0 else 0.4), FRENTE - 1.0), 0.45, 2.0)


static func _patio(f: F) -> void:
	for x: float in [-16.0, 16.0]:
		Plaza.jardinera(f, Rect2(x - 6.0, -6.0, 12.0, 12.0), 0)
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	Kit.turned(f, Vector3(0, 0.17, 0), PackedVector2Array([Vector2(2.6, 0), Vector2(2.6, 0.7), Vector2(2.2, 0.75), Vector2(2.1, 0.4), Vector2(0.4, 0.4), Vector2(0.3, 1.5), Vector2(1.1, 1.8), Vector2(0.2, 1.9), Vector2(0.12, 2.6), Vector2(0, 2.7)]), 12)


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var faroles := PackedFloat32Array()
	var arboles := PackedFloat32Array()
	var bancas := PackedFloat32Array()
	for s: float in [-1.0, 1.0]:
		for x: float in [12.0, 35.0, 51.0, 72.0]:
			faroles.append_array([s * x, 34.5, 0.0, s * x, 65.5, PI])
		for x: float in [28.0, 42.0, 60.0, 71.0, 82.0]:
			arboles.append_array([s * x, 45.0, x, s * (x - 1.0), 56.0, x * 2.0])
		for z: float in [44.0, 52.0, 59.0]:
			bancas.append_array([s * 19.5, z, -s * PI * 0.5])
	return {&"farol": faroles, &"arbol": arboles, &"banca": bancas}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	Palacio.cajas(out, Vector2.ZERO, D)
	Palacio.caja(out, Vector3(0, 0.0, 22.0), Vector3(189.0, 0.34, 100.0))
	Palacio.caja(out, Vector3(0, 2.3, 50), Vector3(3.2, 4.6, 3.2))
	Palacio.caja(out, Vector3(0, 0.6, 0), Vector3(4.6, 1.2, 4.6))
	return out
