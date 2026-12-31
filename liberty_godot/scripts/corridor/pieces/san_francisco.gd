extends RefCounted
## Templo de San Francisco: nave colonial de muros lisos con portada de cantera, torre
## campanario, cúpula y atrio bardeado, junto al antiguo convento. El frente es +Z.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

## Lote girado: x corre a lo largo de la calle (norte a sur) y z hacia el oriente.
const LOTE := Rect2(-79.0, -44.0, 158.0, 88.0)
const ANCHO := 15.0
const FRENTE := 14.0
const FONDO := -40.0
const ALTO := 12.5
const TORRE := Vector2(10.6, 10.4)
const CONVENTO := {
	"ancho": 84.0, "fondo": 64.0, "crujia": 6.6, "patio": Vector2(46.0, 30.0), "paso": true,
	"pisos": [
		{"alto": 5.4, "tipo": &"portal", "r": 1.8, "arranque": 2.7},
		{"alto": 4.4, "tipo": &"balcon", "vano": 1.3, "antepecho": 0.8, "dintel": 2.9},
	],
}
const CONV := Vector3(-34.5, 0, -8)


static func build(f: F, lod: int) -> void:
	var base := f.xf
	var e := Fachada.estilo([F.Layer.STUCCO, Color(0.95, 0.88, 0.76)], [F.Layer.SMOOTH, Color(0.96, 0.82, 0.72)], Color(0.26, 0.17, 0.10), Color(0.33, 0.19, 0.10))
	if lod < 2:
		Plaza.piso(f, LOTE, lod, 9.0)
	Palacio.edificio(f, base * Transform3D(Basis.IDENTITY, CONV), CONVENTO, e, lod)
	f.xf = base * Transform3D(Basis.IDENTITY, Vector3(34.0, 0, 0))
	_nave(f, e, lod)
	_torre(f, e, lod)
	_cupula(f, e, lod)
	if lod == 0:
		_portada(f, e)
	f.xf = base
	if lod == 0:
		_atrio(f)


static func _nave(f: F, e: Dictionary, lod: int) -> void:
	var medio := (FRENTE + FONDO) * 0.5
	C.pinta(f, e["base"])
	f.ambient(0.75, 1.0)
	if lod > 0:
		f.box(Vector3(0, ALTO * 0.5, medio), Vector3(ANCHO, ALTO, FRENTE - FONDO), "b")
		f.box(Vector3(0, ALTO * 0.5, -22.0), Vector3(25.0, ALTO, 12.0), "b")
	else:
		f.box(Vector3(0, ALTO * 0.5, medio), Vector3(ANCHO, ALTO, FRENTE - FONDO), "bs")
		f.box(Vector3(0, ALTO * 0.5, -22.0), Vector3(25.0, ALTO, 12.0), "b")
		Kit.arch_wall(f, -ANCHO * 0.5, ANCHO * 0.5, 0.17, 6.4, 1.9, 3.6, 10, FRENTE)
		C.pinta(f, e["base"])
		C.pano(f, -ANCHO * 0.5, ANCHO * 0.5, 6.4, ALTO, FRENTE)
	Kit.carved(f)
	Kit.moulding(f, Vector2(0, medio), Vector2(ANCHO, FRENTE - FONDO) * 0.5, Kit.entablature(ALTO - 0.7, 0.9, 0.12, 0.45))
	Kit.moulding(f, Vector2(0, -22.0), Vector2(12.5, 6.0), Kit.entablature(ALTO - 0.7, 0.9, 0.12, 0.45), "n")
	if lod > 0:
		return
	# Contrafuertes y ventanas altas de los costados.
	for s: float in [-1.0, 1.0]:
		for z: float in [6.0, -4.0, -13.0, -33.0]:
			C.pinta(f, e["base"])
			Kit.frustum(f, Vector3(s * 7.9, 0.1, z), Vector2(1.1, 0.7), Vector2(0.35, 0.6), 9.5, true)
			f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, 40, 255 if z < -10.0 else 0)
			f.box(Vector3(s * 7.45, 9.0, z + 4.4), Vector3(0.24, 2.6, 1.3), "tb")
			Kit.carved(f)
			for y: float in [7.55, 10.45]:
				f.box(Vector3(s * 7.55, y, z + 4.4), Vector3(0.4, 0.3, 1.9), "")


## Portada de dos cuerpos: pilastras, nicho, ventana del coro y remate mixtilíneo.
static func _portada(f: F, e: Dictionary) -> void:
	var z := FRENTE
	var previo := f.xf
	f.xf = previo * Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	Kit.carved(f)
	f.ambient(0.6, 1.0)
	Kit.arch_sweep(f, 0.17, 3.6, PackedVector2Array([Vector2(1.9, -0.9), Vector2(1.9, 0.0), Vector2(2.0, 0.16), Vector2(2.35, 0.16), Vector2(2.45, 0.0)]), 10)
	C.pinta(f, e["puerta"])
	C.pano(f, -1.9, 1.9, 0.17, 5.5, -0.85)
	for i in 6:
		for x: float in [-1.0, 1.0]:
			C.saliente(f, x - 0.65, x + 0.65, 0.5 + i * 0.75, 1.05 + i * 0.75, -0.85, -0.78)
	Kit.carved(f)
	for s: float in [-1.0, 1.0]:
		for x: float in [3.1, 4.5]:
			Ordenes.column(f, Vector3(s * x, 0.9, 0.35), 0.34, 4.9, 10)
			Ordenes.column(f, Vector3(s * x * 0.86, 7.2, 0.3), 0.26, 3.3, 8)
			f.box(Vector3(s * x, 0.5, 0.35), Vector3(1.0, 0.9, 0.9), "bn")
		Ordenes.pinnacle(f, Vector3(s * 5.0, 7.0, 0.4), 0.35, 1.9)
	C.saliente(f, -5.5, 5.5, 5.8, 6.6, 0.0, 0.75)
	C.saliente(f, -5.8, 5.8, 6.6, 6.95, 0.0, 1.0)
	C.saliente(f, -4.6, 4.6, 10.5, 11.2, 0.0, 0.7)
	C.saliente(f, -1.5, 1.5, 7.3, 10.2, 0.0, 0.2)
	f.paint(F.Layer.SMOOTH, e["vidrio"], F.Mode.GLASS, 12, 255)
	C.pano(f, -0.95, 0.95, 7.8, 9.8, 0.22)
	_frontis(f, e)
	f.xf = previo


## Remate curvo de la fachada con nicho y cruz.
static func _frontis(f: F, e: Dictionary) -> void:
	C.pinta(f, e["base"])
	var y := ALTO + 0.2
	var borde: Array[Vector2] = [Vector2(-7.5, 0), Vector2(-7.0, 0.9), Vector2(-5.2, 1.1), Vector2(-4.0, 2.2), Vector2(-2.2, 2.6), Vector2(-1.2, 4.0), Vector2(1.2, 4.0), Vector2(2.2, 2.6), Vector2(4.0, 2.2), Vector2(5.2, 1.1), Vector2(7.0, 0.9), Vector2(7.5, 0)]
	for i in borde.size() - 1:
		var a := borde[i]
		var b := borde[i + 1]
		C.pinta(f, e["base"])
		f.quad(Vector3(a.x, y - 0.2, 0), Vector3(b.x, y - 0.2, 0), Vector3(b.x, y + b.y, 0), Vector3(a.x, y + a.y, 0))
		f.quad(Vector3(b.x, y - 0.2, -0.7), Vector3(a.x, y - 0.2, -0.7), Vector3(a.x, y + a.y, -0.7), Vector3(b.x, y + b.y, -0.7))
		Kit.carved(f)
		f.quad(Vector3(a.x, y + a.y, 0.25), Vector3(b.x, y + b.y, 0.25), Vector3(b.x, y + b.y, -0.8), Vector3(a.x, y + a.y, -0.8))
		f.quad(Vector3(a.x, y + a.y - 0.3, 0.25), Vector3(b.x, y + b.y - 0.3, 0.25), Vector3(b.x, y + b.y, 0.25), Vector3(a.x, y + a.y, 0.25))
	Ordenes.niche(f, Vector3(0, y + 0.3, 0.05), 0.55, 1.9)
	Ordenes.cross(f, Vector3(0, y + 4.0, -0.3), 1.8)


static func _torre(f: F, e: Dictionary, lod: int) -> void:
	var c := TORRE
	C.pinta(f, e["base"])
	f.ambient(0.75, 1.0)
	f.box(Vector3(c.x, 8.0, c.y), Vector3(6.4, 16.0, 6.4), "bt")
	if lod == 2:
		f.box(Vector3(c.x, 18.5, c.y), Vector3(5.2, 5.0, 5.2), "b")
		return
	Kit.carved(f)
	Kit.moulding(f, c, Vector2(3.2, 3.2), Kit.entablature(15.4, 1.0, 0.15, 0.55))
	Kit.moulding(f, c, Vector2(2.6, 2.6), Kit.entablature(20.6, 0.9, 0.12, 0.5))
	if lod > 0:
		C.pinta(f, e["base"])
		f.box(Vector3(c.x, 18.5, c.y), Vector3(5.2, 4.4, 5.2), "bt")
	else:
		var previo := f.xf
		for lado in 4:
			f.xf = previo * Transform3D(Basis(Vector3.UP, lado * PI * 0.5), Vector3(c.x, 0, c.y)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.6))
			C.pinta(f, e["base"])
			Kit.arch_wall(f, -2.6, 2.6, 16.4, 20.7, 1.0, 18.4, 8)
			Kit.carved(f)
			Kit.arch_sweep(f, 16.4, 18.4, PackedVector2Array([Vector2(1.0, -0.8), Vector2(1.0, 0.0), Vector2(1.05, 0.1), Vector2(1.3, 0.1), Vector2(1.35, 0)]), 8)
			for x: float in [-2.1, 2.1]:
				C.saliente(f, x - 0.28, x + 0.28, 16.4, 20.6, 0.0, 0.16, "lr")
		f.xf = previo
		Ordenes.bell(f, Vector3(c.x, 19.3, c.y), 0.7)
		Kit.carved(f)
	Kit.turned(f, Vector3(c.x, 21.4, c.y), PackedVector2Array([Vector2(2.5, 0), Vector2(2.4, 0.7), Vector2(1.9, 1.7), Vector2(1.0, 2.4), Vector2(0.6, 2.6), Vector2(0.6, 3.6), Vector2(0.2, 4.2), Vector2(0, 4.6)]), 12 if lod == 0 else 6)
	if lod == 0:
		Ordenes.cross(f, Vector3(c.x, 25.9, c.y), 1.5)


static func _cupula(f: F, e: Dictionary, lod: int) -> void:
	var n := 16 if lod == 0 else 8
	C.pinta(f, e["base"])
	f.ambient(0.8, 1.0)
	if lod == 2:
		Kit.turned(f, Vector3(0, ALTO, -22), PackedVector2Array([Vector2(5.5, 0), Vector2(5.2, 5.0), Vector2(0.6, 10.0)]), 6)
		return
	Kit.turned(f, Vector3(0, ALTO, -22), PackedVector2Array([Vector2(5.4, 0), Vector2(5.4, 3.0), Vector2(5.8, 3.2), Vector2(5.8, 3.5)]), n)
	f.paint(F.Layer.ROOF_TILE, Color(0.86, 0.58, 0.40))
	Kit.turned(f, Vector3(0, ALTO + 3.5, -22), PackedVector2Array([Vector2(5.5, 0), Vector2(5.2, 1.7), Vector2(4.2, 3.4), Vector2(2.6, 4.6), Vector2(1.1, 5.1)]), n)
	Kit.carved(f)
	Kit.turned(f, Vector3(0, ALTO + 8.5, -22), PackedVector2Array([Vector2(1.1, 0), Vector2(1.0, 1.8), Vector2(1.3, 2.0), Vector2(0.6, 2.8), Vector2(0, 3.3)]), 8)


## Barda del atrio con tres accesos, cruz atrial y jardineras.
static func _atrio(f: F) -> void:
	for t: Vector2 in [Vector2(10, 24), Vector2(44, 58), Vector2(62, 78)]:
		Plaza.reja(f, Vector2(t.x, 43.0), Vector2(t.y, 43.0), 2.0)
	Kit.carved(f)
	Kit.moulding(f, Vector2(34, 32), Vector2(0.7, 0.7), PackedVector2Array([Vector2(1.0, 0.17), Vector2(1.0, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.85), Vector2(0, 0.85), Vector2(0, 2.0), Vector2(0.2, 2.1), Vector2(0.2, 2.3), Vector2(-0.6, 2.3)]))
	Ordenes.cross(f, Vector3(34, 2.3, 32), 3.4)
	for r: Rect2 in [Rect2(11, 22, 14, 14), Rect2(56, 22, 18, 14), Rect2(56, -36, 18, 44), Rect2(-70, 28, 28, 9), Rect2(-28, 28, 28, 9)]:
		Plaza.jardinera(f, r, 0)


## Anclas en ejes del mundo: la pieza gira un cuarto de vuelta y su x corre hacia el norte.
static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var locales: Array[Vector2] = [Vector2(18, 29), Vector2(61, 29), Vector2(70, 29), Vector2(65, 0), Vector2(65, -14), Vector2(65, -28), Vector2(-64, 32), Vector2(-48, 32), Vector2(-22, 32), Vector2(-6, 32)]
	var arboles := PackedFloat32Array()
	for p in locales:
		arboles.append_array([p.y, -p.x, p.x])
	var faroles := PackedFloat32Array()
	for x: float in [-72.0, -35.0, 6.0, 28.0, 40.0]:
		faroles.append_array([39.0, -x, PI * 0.5])
	return {&"arbol": arboles, &"farol": faroles}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	Palacio.caja(out, Vector3.ZERO, Vector3(LOTE.size.x, 0.34, LOTE.size.y))
	Palacio.cajas(out, Vector2(CONV.x, CONV.z), CONVENTO)
	Palacio.caja(out, Vector3(34, ALTO * 0.5, (FRENTE + FONDO) * 0.5), Vector3(ANCHO + 0.6, ALTO, FRENTE - FONDO))
	Palacio.caja(out, Vector3(34, ALTO * 0.5, -22), Vector3(25.0, ALTO, 12.0))
	Palacio.caja(out, Vector3(34 + TORRE.x, 10.0, TORRE.y), Vector3(6.4, 20.0, 6.4))
	for t: Vector2 in [Vector2(10, 24), Vector2(44, 58), Vector2(62, 78)]:
		Palacio.caja(out, Vector3((t.x + t.y) * 0.5, 1.1, 43.0), Vector3(t.y - t.x, 2.2, 0.5))
	Palacio.caja(out, Vector3(34, 1.2, 32), Vector3(2.4, 2.4, 2.4))
	return out
