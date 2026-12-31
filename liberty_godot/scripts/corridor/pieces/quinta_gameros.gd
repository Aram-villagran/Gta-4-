extends RefCounted
## Quinta Gameros: casona art nouveau de dos pisos y mansarda, con torreón de chapitel,
## terraza semicircular, jardín francés y reja. Frente al sur (+Z).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const LOTE := Rect2(-54.0, -69.0, 108.0, 135.0)
const CASA := Vector3(0, 0, -12)
const D := {
	"ancho": 40.0, "fondo": 30.0, "crujia": 5.0, "crujia_atras": 6.8,
	"pisos": [
		{"alto": 6.2, "tipo": &"arco", "r": 1.3, "arranque": 3.6},
		{"alto": 5.4, "tipo": &"balcon", "vano": 1.9, "antepecho": 0.15, "dintel": 3.6},
	],
}
const PIZARRA := Color(0.34, 0.37, 0.42)
const TORRE := Vector3(17.5, 0, 1.5)
const JARDIN: Array[Rect2] = [
	Rect2(-50, 22, 40, 34), Rect2(10, 22, 40, 34), Rect2(-50, -26, 24, 40), Rect2(26, -26, 24, 40), Rect2(-50, -62, 100, 26),
]


static func build(f: F, lod: int) -> void:
	var base := f.xf
	var e := Fachada.estilo([F.Layer.STUCCO, Color(0.93, 0.80, 0.68)], [F.Layer.SMOOTH, Color(0.98, 0.93, 0.86)], Color(0.92, 0.88, 0.80), Color(0.30, 0.17, 0.09))
	if lod < 2:
		Plaza.piso(f, LOTE, lod, 9.0)
	Palacio.edificio(f, base * Transform3D(Basis.IDENTITY, CASA), D, e, lod)
	f.xf = base
	_techo(f, e, lod)
	_torreon(f, e, lod)
	if lod >= 2:
		return
	for r in JARDIN:
		Plaza.jardinera(f, r, lod)
	if lod == 0:
		_porche(f)
		_cerca(f)


static func _techo(f: F, e: Dictionary, lod: int) -> void:
	var y := Palacio.altura(D) + 0.4
	f.paint(F.Layer.CONCRETE, PIZARRA)
	f.ambient(0.8, 1.0)
	Kit.frustum(f, Vector3(CASA.x, y, CASA.z), Vector2(18.6, 13.6), Vector2(16.4, 11.4), 4.4)
	Kit.frustum(f, Vector3(CASA.x, y + 4.4, CASA.z), Vector2(16.4, 11.4), Vector2(9.0, 3.0), 2.0, true)
	if lod > 0:
		return
	Kit.carved(f)
	Kit.moulding(f, Vector2(CASA.x, CASA.z), Vector2(16.4, 11.4), PackedVector2Array([Vector2(0, y + 4.2), Vector2(0.3, y + 4.35), Vector2(0.3, y + 4.6), Vector2(-0.2, y + 4.7)]))
	for lado in 4:
		var w := 40.0 if lado % 2 == 0 else 30.0
		var h := 30.0 if lado % 2 == 0 else 40.0
		var previo := f.xf
		f.xf = previo * Transform3D(Basis.IDENTITY, CASA) * Transform3D(Basis(Vector3.UP, lado * PI * 0.5), Vector3.ZERO)
		for x: float in ([-w * 0.3, 0.0, w * 0.3] if w > 35.0 else [-w * 0.22, w * 0.22]):
			_buharda(f, e, Vector3(x, y, h * 0.5 - 1.6), 0.0 if lado > 0 or x != 0.0 else 1.0)
		f.xf = previo
	for x: float in [-11.0, 11.0]:
		C.pinta(f, e["base"])
		f.box(Vector3(x, y + 6.0, CASA.z), Vector3(1.6, 3.6, 1.0), "b")


## Buharda de ojo de buey con copete curvo; la central es mayor.
static func _buharda(f: F, e: Dictionary, p: Vector3, mayor: float) -> void:
	var a := 1.2 + mayor * 0.7
	var h := 2.5 + mayor * 0.9
	Kit.carved(f)
	f.box(p + Vector3(0, h * 0.5, -0.6), Vector3(a * 2.0, h, 2.0), "b")
	var filas: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for i in 9:
		var g := PI * i / 8.0
		filas[0].append(Vector3(p.x - cos(g) * (a + 0.2), p.y + h + sin(g) * 0.9, p.z + 0.55))
		filas[1].append(Vector3(p.x - cos(g) * (a + 0.2), p.y + h + sin(g) * 0.9, p.z - 1.6))
	for i in 8:
		f.quad(filas[0][i], filas[0][i + 1], filas[1][i + 1], filas[1][i])
		f.tri(Vector3(p.x, p.y + h, p.z + 0.55), filas[0][i + 1], filas[0][i])
	f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, 90, 0)
	Kit.disc(f, Vector2(p.x, p.y + h * 0.62), p.z + 0.43, a * 0.62, 12)


## Torreón cilíndrico de esquina con ventanas altas y chapitel de pizarra.
static func _torreon(f: F, e: Dictionary, lod: int) -> void:
	var alto := Palacio.altura(D) + 3.4
	var n := 16 if lod == 0 else 8
	C.pinta(f, e["base"])
	f.ambient(0.8, 1.0)
	Kit.turned(f, TORRE, PackedVector2Array([Vector2(4.1, 0), Vector2(4.1, 0.9), Vector2(3.8, 1.0), Vector2(3.8, alto - 0.7)]), n)
	Kit.carved(f)
	for y: float in [6.0, 11.4, alto - 0.8]:
		Kit.turned(f, TORRE, PackedVector2Array([Vector2(3.8, y - 0.3), Vector2(4.1, y - 0.1), Vector2(4.25, y + 0.25), Vector2(4.25, y + 0.45), Vector2(3.8, y + 0.55)]), n)
	f.paint(F.Layer.CONCRETE, PIZARRA)
	Kit.turned(f, TORRE, PackedVector2Array([Vector2(4.4, alto - 0.3), Vector2(3.7, alto + 1.4), Vector2(2.4, alto + 3.4), Vector2(1.0, alto + 5.4), Vector2(0.15, alto + 7.4), Vector2(0, alto + 9.0)]), n)
	if lod > 0:
		return
	var previo := f.xf
	for i in 7:
		f.xf = previo * Transform3D(Basis(Vector3.UP, -0.75 + i * 0.52), TORRE) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 3.78))
		for y: float in [1.6, 7.4, 12.3]:
			var h := 3.4 if y < 12.0 else 1.5
			Kit.carved(f)
			C.saliente(f, -0.72, 0.72, y - 0.25, y + h + 0.3, 0.0, 0.1)
			f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, i * 30 + int(y), 255 if i == 3 else 0)
			C.pano(f, -0.52, 0.52, y, y + h, 0.12)
			C.pinta(f, e["marco"])
			C.pano(f, -0.04, 0.04, y, y + h, 0.14)
	f.xf = previo


## Terraza de acceso con columnas, balaustrada y escalinata curva hacia el jardín.
static func _porche(f: F) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	for i in 4:
		var r := 8.5 - i * 0.4
		Kit.turned(f, Vector3(0, 0, 3.0), PackedVector2Array([Vector2(r, 0.17 + i * 0.16), Vector2(r, 0.32 + i * 0.16), Vector2(r - 0.45, 0.33 + i * 0.16)]), 20)
	Kit.turned(f, Vector3(0, 0, 3.0), PackedVector2Array([Vector2(6.9, 0.17), Vector2(6.9, 0.99), Vector2(0, 1.0)]), 20)
	for i in 6:
		var g := PI * (i + 0.5) / 6.0
		Ordenes.column(f, Vector3(cos(g) * 5.6, 1.0, 3.0 + sin(g) * 5.6), 0.3, 4.4, 8)
	Kit.turned(f, Vector3(0, 0, 3.0), PackedVector2Array([Vector2(5.1, 5.4), Vector2(6.0, 5.4), Vector2(6.0, 5.9), Vector2(6.4, 6.1), Vector2(6.4, 6.3), Vector2(0, 6.35)]), 20)


static func _cerca(f: F) -> void:
	var a := LOTE.position + Vector2.ONE
	var b := LOTE.end - Vector2.ONE
	Plaza.reja(f, Vector2(a.x, b.y), Vector2(-5, b.y))
	Plaza.reja(f, Vector2(5, b.y), b)
	Plaza.reja(f, b, Vector2(b.x, a.y))
	Plaza.reja(f, a, Vector2(a.x, b.y))
	Plaza.reja(f, Vector2(b.x, a.y), a)


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var arboles := PackedFloat32Array()
	var faroles := PackedFloat32Array()
	var bancas := PackedFloat32Array()
	for s: float in [-1.0, 1.0]:
		for p: Vector2 in [Vector2(20, 30), Vector2(44, 30), Vector2(44, 50), Vector2(20, 50), Vector2(40, 6), Vector2(40, -18), Vector2(44, -48), Vector2(16, -52)]:
			arboles.append_array([s * p.x, p.y, p.x + p.y])
		for z: float in [16.0, 34.0, 58.0]:
			faroles.append_array([s * 7.5, z, 0.0])
		bancas.append_array([s * 8.4, 44.0, -s * PI * 0.5, s * 8.4, 28.0, -s * PI * 0.5])
	return {&"arbol": arboles, &"farol": faroles, &"banca": bancas}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var c := LOTE.get_center()
	Palacio.caja(out, Vector3(c.x, 0.0, c.y), Vector3(LOTE.size.x, 0.34, LOTE.size.y))
	Palacio.cajas(out, Vector2(CASA.x, CASA.z), D)
	Palacio.caja(out, TORRE + Vector3(0, 8, 0), Vector3(7.0, 16.0, 7.0))
	Palacio.caja(out, Vector3(0, 0.5, 5.0), Vector3(11.0, 1.0, 9.0))
	for i in 4:
		var r := 8.5 - i * 0.4
		Palacio.caja(out, Vector3(0, 0.08 + i * 0.16, 3.0), Vector3(r, 0.5, r * 1.9))
	for s: float in [-1.0, 1.0]:
		Palacio.caja(out, Vector3(s * 29.0, 1.2, LOTE.end.y - 1.0), Vector3(48.0, 2.4, 0.5))
		Palacio.caja(out, Vector3(s * 53.0, 1.2, c.y), Vector3(0.5, 2.4, 133.0))
	Palacio.caja(out, Vector3(0, 1.2, LOTE.position.y + 1.0), Vector3(106.0, 2.4, 0.5))
	return out
