extends RefCounted
## Plaza Mayor de Chihuahua: el Ángel de la Libertad sobre su columna, al centro de una
## explanada con fuentes y arboledas, entre dos edificios públicos que cierran los costados.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const AREA := Rect2(-94.5, -119.5, 189.0, 211.0)
const PONIENTE := {
	"ancho": 118.0, "fondo": 30.0, "crujia": 6.6, "crujia_atras": 13.0,
	"pisos": [
		{"alto": 5.8, "tipo": &"portal", "r": 1.9, "arranque": 2.9},
		{"alto": 4.8, "tipo": &"balcon", "vano": 1.7, "antepecho": 0.15, "dintel": 3.2},
	],
}
const ORIENTE := {
	"ancho": 118.0, "fondo": 30.0, "crujia": 7.4, "crujia_atras": 13.0,
	"pisos": [
		{"alto": 6.4, "tipo": &"arco", "r": 1.5, "arranque": 3.7},
		{"alto": 5.0, "tipo": &"balcon", "vano": 2.0, "antepecho": 0.15, "dintel": 3.4},
		{"alto": 4.2, "tipo": &"balcon", "vano": 2.0, "antepecho": 0.8, "dintel": 3.0},
	],
}
const LADO := 77.0
const COLUMNA := 17.0
const ORO := Color(0.93, 0.66, 0.22)
const JARDIN: Array[Rect2] = [
	Rect2(-50, -100, 36, 22), Rect2(14, -100, 36, 22), Rect2(-50, -66, 26, 34), Rect2(24, -66, 26, 34),
	Rect2(-50, 30, 26, 34), Rect2(24, 30, 26, 34),
]


static func build(f: F, lod: int) -> void:
	var base := f.xf
	if lod < 2:
		Plaza.piso(f, AREA, lod, 10.5)
	_costados(f, base, lod)
	f.xf = base
	_columna(f, lod)
	_angel(f, 3.4 + COLUMNA + 1.9, lod)
	if lod >= 2:
		return
	for r in JARDIN:
		Plaza.jardinera(f, r, lod)
	for z: float in [-52.0, 48.0]:
		_fuente(f, z, lod)


static func _costados(f: F, base: Transform3D, lod: int) -> void:
	var rosa := Fachada.estilo([F.Layer.STUCCO, Color(0.96, 0.78, 0.66)], [F.Layer.SMOOTH, Color(0.98, 0.88, 0.80)], Color(0.24, 0.17, 0.12), Color(0.30, 0.18, 0.11))
	var gris := Fachada.estilo([F.Layer.ASHLAR, Color(0.98, 0.93, 0.86)], [F.Layer.SMOOTH, Color(0.95, 0.90, 0.83)], Color(0.16, 0.18, 0.2), Color(0.22, 0.16, 0.12))
	Palacio.edificio(f, base * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-LADO, 0, -14)), PONIENTE, rosa, lod)
	Palacio.edificio(f, base * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(LADO, 0, -14)), ORIENTE, gris, lod)


## Gradas ochavadas, dado con tableros y fuste acanalado con anillos.
static func _columna(f: F, lod: int) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	if lod > 0:
		f.box(Vector3(0, 0.8, 0), Vector3(12.0, 1.4, 12.0))
		f.box(Vector3(0, 2.6, 0), Vector3(6.0, 2.4, 6.0))
		Kit.turned(f, Vector3.ZERO, PackedVector2Array([Vector2(1.4, 3.8), Vector2(1.1, COLUMNA + 1.9), Vector2(1.9, COLUMNA + 2.8), Vector2(0.9, COLUMNA + 3.6)]), 7)
		return
	for i in 5:
		Kit.octo_sweep(f, PackedVector2Array([Vector2(8.2 - i * 0.88, 0.17 + i * 0.24), Vector2(8.2 - i * 0.88, 0.41 + i * 0.24), Vector2(7.32 - i * 0.88, 0.41 + i * 0.24)]))
	Kit.wall(f)
	Kit.octo_sweep(f, PackedVector2Array([Vector2(3.8, 1.37), Vector2(3.8, 1.8), Vector2(3.2, 2.0), Vector2(3.0, 3.3), Vector2(3.4, 3.5), Vector2(3.4, 3.8), Vector2(1.0, 3.9)]))
	Kit.carved(f)
	var p := PackedVector2Array([Vector2(1.7, 3.8), Vector2(1.7, 4.2), Vector2(1.35, 4.6), Vector2(1.25, 5.0)])
	for i in 4:
		var y := 5.0 + (COLUMNA - 3.6) * (i + 1) / 4.0
		p.append_array([Vector2(1.22 - i * 0.05, y - 0.35), Vector2(1.38 - i * 0.05, y - 0.25), Vector2(1.38 - i * 0.05, y - 0.05), Vector2(1.18 - i * 0.05, y)])
	p.append_array([Vector2(1.05, COLUMNA + 1.9), Vector2(1.9, COLUMNA + 2.7), Vector2(1.9, COLUMNA + 3.0), Vector2(1.2, COLUMNA + 3.1), Vector2(1.1, COLUMNA + 3.6), Vector2(0, COLUMNA + 3.7)])
	Kit.turned(f, Vector3.ZERO, p, 14)
	for i in 4:
		var giro := PI * 0.25 + i * PI * 0.5
		Ordenes.pinnacle(f, Vector3(sin(giro) * 6.3, 0.77, cos(giro) * 6.3), 0.5, 2.4)


## Ángel dorado: túnica, brazo con la espada en alto y dos alas de tres órdenes de plumas.
static func _angel(f: F, y: float, lod: int) -> void:
	f.paint(F.Layer.SMOOTH, ORO, F.Mode.METAL, 90, 190)
	f.ambient(0.85, 1.0)
	var lados := 10 if lod == 0 else 5
	Kit.turned(f, Vector3(0, y, 0), PackedVector2Array([Vector2(0.85, 0), Vector2(0.6, 0.9), Vector2(0.42, 1.8), Vector2(0.52, 2.5), Vector2(0.4, 2.85), Vector2(0.14, 2.95)]), lados)
	Kit.turned(f, Vector3(0, y + 2.9, 0), PackedVector2Array([Vector2(0.1, 0), Vector2(0.24, 0.16), Vector2(0.26, 0.34), Vector2(0.14, 0.54), Vector2(0, 0.58)]), lados)
	f.beam(Vector3(0.42, y + 2.6, 0), Vector3(1.0, y + 3.7, 0.15), 0.2, 0.2)
	f.beam(Vector3(1.0, y + 3.6, 0.15), Vector3(1.1, y + 5.3, 0.2), 0.12, 0.05)
	f.beam(Vector3(-0.42, y + 2.6, 0), Vector3(-0.95, y + 1.8, 0.5), 0.2, 0.2)
	for s: float in [-1.0, 1.0]:
		for i in 5:
			var a := Vector3(s * 0.2, y + 2.6 - i * 0.12, -0.3)
			var b := Vector3(s * (3.1 - i * 0.36), y + 5.1 - i * 1.0, -1.0)
			var c := Vector3(s * (2.2 - i * 0.22), y + 3.1 - i * 0.7, -0.7)
			f.tri(a, c, b)
			f.tri(a, b, c)


static func _fuente(f: F, z: float, lod: int) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	Kit.turned(f, Vector3(0, 0, z), PackedVector2Array([Vector2(7.4, 0.17), Vector2(7.4, 0.45), Vector2(6.9, 0.5), Vector2(6.9, 0.85), Vector2(6.4, 0.85), Vector2(6.4, 0.45)]), 24 if lod == 0 else 8)
	f.paint(F.Layer.SMOOTH, Color(0.16, 0.36, 0.40), F.Mode.METAL, 40, 40)
	Kit.turned(f, Vector3(0, 0, z), PackedVector2Array([Vector2(6.45, 0.62), Vector2(0, 0.62)]), 12)
	if lod > 0:
		return
	Kit.carved(f)
	Kit.turned(f, Vector3(0, 0, z), PackedVector2Array([Vector2(0.9, 0.5), Vector2(0.45, 1.2), Vector2(0.5, 1.9), Vector2(2.4, 2.3), Vector2(2.5, 2.5), Vector2(0.4, 2.45), Vector2(0.3, 3.4), Vector2(1.2, 3.7), Vector2(1.2, 3.8), Vector2(0.15, 3.85), Vector2(0.1, 4.6), Vector2(0, 4.7)]), 14)


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var faroles := PackedFloat32Array()
	var arboles := PackedFloat32Array()
	var bancas := PackedFloat32Array()
	var palmas := PackedFloat32Array()
	for s: float in [-1.0, 1.0]:
		for z: float in [-108.0, -72.0, -28.0, -12.0, 12.0, 26.0, 68.0, 86.0]:
			faroles.append_array([s * 20.0, z, 0.0, s * 54.0, z, 0.0])
		for r in JARDIN:
			var c := r.get_center()
			if signf(c.x) == s:
				for d: Vector2 in [Vector2(-9, -8), Vector2(9, -8), Vector2(-9, 8), Vector2(9, 8), Vector2.ZERO]:
					arboles.append_array([c.x + d.x, c.y + d.y, c.x + d.y * 3.0])
				bancas.append_array([c.x - s * (r.size.x * 0.5 + 0.9), c.y, -s * PI * 0.5, c.x, r.end.y + 0.9, 0.0])
		for z: float in [-20.0, 20.0]:
			palmas.append_array([s * 30.0, z, z, s * 44.0, z, s])
	return {&"farol": faroles, &"arbol": arboles, &"banca": bancas, &"palma": palmas}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	Palacio.caja(out, Vector3(0, 0.0, AREA.get_center().y), Vector3(AREA.size.x, 0.34, AREA.size.y))
	for s: float in [-1.0, 1.0]:
		var h := Palacio.altura(PONIENTE if s < 0.0 else ORIENTE)
		Palacio.caja(out, Vector3(s * (LADO + (1.8 if s < 0.0 else 0.0)), h * 0.5, -14), Vector3(26.4 if s < 0.0 else 30.0, h, 118.0))
	for i in 5:
		var w := (8.2 - i * 0.88) * 2.0
		Palacio.caja(out, Vector3(0, 0.16 + i * 0.24, 0), Vector3(w * 0.92, 0.5, w * 0.92))
	Palacio.caja(out, Vector3(0, 8.0, 0), Vector3(6.0, 16.0, 6.0))
	for z: float in [-52.0, 48.0]:
		Palacio.caja(out, Vector3(0, 0.45, z), Vector3(12.8, 0.9, 12.8), PI * 0.25)
		Palacio.caja(out, Vector3(0, 0.45, z), Vector3(12.8, 0.9, 12.8))
	return out
