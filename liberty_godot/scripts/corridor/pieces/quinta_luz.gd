extends RefCounted
## Museo Casa de Villa, la Quinta Luz: casona de dos patios en estuco rosado con marcos de
## cantera, barda almenada y corral arbolado. Frente al sur (+Z).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const LOTE := Rect2(-54.0, -69.0, 108.0, 138.0)
const CASA := Vector3(0, 0, 32)
const ANEXO := Vector3(0, 0, -34)
const D := {
	"ancho": 92.0, "fondo": 52.0, "crujia": 6.2, "crujia_atras": 9.0, "patio": Vector2(56.0, 26.0), "paso": true,
	"pisos": [
		{"alto": 5.2, "tipo": &"balcon", "vano": 1.6, "antepecho": 0.2, "dintel": 3.4},
		{"alto": 4.6, "tipo": &"balcon", "vano": 1.5, "antepecho": 0.15, "dintel": 3.1},
	],
}
const BAJO := {
	"ancho": 92.0, "fondo": 18.0, "crujia": 6.6, "crujia_atras": 9.0,
	"pisos": [{"alto": 4.6, "tipo": &"portal", "r": 1.8, "arranque": 2.0}],
}


static func build(f: F, lod: int) -> void:
	var base := f.xf
	var e := Fachada.estilo([F.Layer.STUCCO, Color(0.88, 0.58, 0.46)], [F.Layer.SMOOTH, Color(0.96, 0.88, 0.78)], Color(0.30, 0.18, 0.10), Color(0.36, 0.20, 0.10))
	if lod < 2:
		Plaza.piso(f, LOTE, lod, 9.0)
	Palacio.edificio(f, base * Transform3D(Basis.IDENTITY, CASA), D, e, lod)
	Palacio.edificio(f, base * Transform3D(Basis.IDENTITY, ANEXO), BAJO, e, lod)
	f.xf = base
	_almenas(f, e, lod)
	if lod >= 2:
		return
	for x: float in [-28.0, 4.0]:
		Plaza.jardinera(f, Rect2(x, -20.0, 24.0, 22.0), lod)
	if lod == 0:
		for x: float in [-16.0, 6.0]:
			Plaza.jardinera(f, Rect2(x, 27.0, 10.0, 10.0), 0)
		_portada(f, e)


## Torrecillas almenadas de las esquinas del frente, seña de la casa.
static func _almenas(f: F, e: Dictionary, lod: int) -> void:
	var y := Palacio.altura(D)
	for x: float in [-43.5, 43.5]:
		C.pinta(f, e["base"])
		f.ambient(0.8, 1.0)
		f.box(Vector3(x, y + 1.6, 55.0), Vector3(5.4, 3.4, 6.4), "b")
		if lod > 0:
			continue
		C.pinta(f, e["adorno"])
		for i in 4:
			f.box(Vector3(x - 2.1 + i * 1.4, y + 3.65, 57.95), Vector3(0.7, 0.8, 0.5), "b")
			f.box(Vector3(x - 2.1 + i * 1.4, y + 3.65, 52.05), Vector3(0.7, 0.8, 0.5), "b")


## Marco de cantera del zaguán con escudo y placa del museo.
static func _portada(f: F, e: Dictionary) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	for s: float in [-1.0, 1.0]:
		C.saliente(f, s * 2.0 - 0.45, s * 2.0 + 0.45, 0.17, 4.6, 58.0, 58.3)
	C.saliente(f, -3.0, 3.0, 4.6, 5.3, 58.0, 58.5)
	f.tri(Vector3(-3.0, 5.3, 58.3), Vector3(3.0, 5.3, 58.3), Vector3(0, 6.5, 58.3))
	C.pinta(f, e["puerta"])
	C.saliente(f, -8.4, -6.2, 1.5, 2.6, 58.0, 58.08)


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var arboles := PackedFloat32Array()
	var faroles := PackedFloat32Array()
	for s: float in [-1.0, 1.0]:
		arboles.append_array([s * 11.0, 32.0, s, s * 11.0, -14.0, 2.0, s * 22.0, -4.0, s, s * 48.0, -58.0, 1.0, s * 24.0, -58.0, 4.0, s * 49.5, -8.0, 3.0])
		faroles.append_array([s * 4.0, 63.0, 0.0, s * 26.0, 63.0, 0.0, s * 36.0, -10.0, 0.0])
	return {&"arbol": arboles, &"farol": faroles}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	Palacio.caja(out, Vector3.ZERO, Vector3(LOTE.size.x, 0.34, LOTE.size.y))
	Palacio.caja(out, Vector3(ANEXO.x, 2.3, ANEXO.z), Vector3(92.0, 4.6, 11.0))
	Palacio.cajas(out, Vector2(CASA.x, CASA.z), D)
	return out
