extends RefCounted
## Suelo de plaza y jardín: losas con bandas, jardineras, escalinatas, rejas y pedestales.
## Coordenadas en planta (x, z) del marco actual de la fragua.

const F := preload("res://scripts/corridor/mesh_forge.gd")
const Figuras := preload("res://scripts/corridor/pieces/plaza_figuras.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Ordenes := preload("res://scripts/corridor/pieces/cantera_ordenes.gd")
const C := preload("res://scripts/corridor/kit/caras.gd")

const PISO := 0.17
const CESPED := Color(0.72, 0.84, 0.46)
const LOSA := Color(0.96, 0.84, 0.76)
const BANDA := Color(0.80, 0.60, 0.54)


static func losa(f: F, r: Rect2, y: float) -> void:
	C.encima(f, r.position.x, r.end.x, y, r.position.y, r.end.y)


## Piso enlosado, de cerca lleva una retícula de bandas de cantera cada `modulo` metros.
static func piso(f: F, r: Rect2, lod: int, modulo := 9.0) -> void:
	f.ambient(0.95, 0.95)
	f.paint(F.Layer.SIDEWALK, LOSA)
	losa(f, r, PISO)
	if lod > 0:
		return
	f.paint(F.Layer.ASHLAR, BANDA)
	var n := Vector2i((r.size / modulo).round())
	for i in range(1, n.x):
		losa(f, Rect2(r.position.x + r.size.x * i / n.x - 0.18, r.position.y, 0.36, r.size.y), PISO + 0.01)
	for i in range(1, n.y):
		losa(f, Rect2(r.position.x, r.position.y + r.size.y * i / n.y - 0.18, r.size.x, 0.36), PISO + 0.012)


## Jardinera con guarnición de cantera, pasto y setos de lavanda en el borde.
static func jardinera(f: F, r: Rect2, lod: int) -> void:
	var c := r.get_center()
	f.paint(F.Layer.ASHLAR, Kit.CARVED)
	f.ambient(0.7, 1.0)
	if lod > 0:
		f.paint(F.Layer.DIRT, CESPED)
		losa(f, r, 0.4)
		return
	Kit.moulding(f, c, r.size * 0.5, PackedVector2Array([Vector2(0, PISO), Vector2(0, 0.5), Vector2(-0.35, 0.5), Vector2(-0.35, 0.4)]))
	f.paint(F.Layer.DIRT, CESPED)
	losa(f, r.grow(-0.35), 0.42)
	f.paint(F.Layer.DIRT, Color(0.62, 0.86, 0.42))
	f.ambient(0.55, 1.0)
	Kit.moulding(f, c, r.size * 0.5 - Vector2.ONE * 0.95, PackedVector2Array([Vector2(0.3, 0.42), Vector2(0.36, 0.7), Vector2(0.2, 0.92), Vector2(-0.2, 0.95), Vector2(-0.36, 0.7), Vector2(-0.3, 0.42)]))


## Escalinata recta que sube hacia -Z hasta `alto`, con el descanso en `z`.
static func escalones(f: F, x0: float, x1: float, z: float, alto: float, n: int) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	for i in n:
		var y := alto * (n - i) / n
		var b := z + (i + 1) * 0.34
		C.pano(f, x0, x1, y - alto / n, y, b)
		C.encima(f, x0, x1, y, b - 0.34, b)


## Reja de hierro entre pilares de cantera, de `a` a `b`.
static func reja(f: F, a: Vector2, b: Vector2, alto := 2.4) -> void:
	var largo := a.distance_to(b)
	var previo := f.xf
	f.xf = previo * Transform3D(Basis(Vector3.UP, -(b - a).angle()), Vector3(a.x, 0.0, a.y))
	var n := maxi(1, roundi(largo / 5.0))
	for i in n + 1:
		var x := largo * i / n
		Kit.wall(f)
		f.ambient(0.7, 1.0)
		f.box(Vector3(x, alto * 0.5 + 0.1, 0), Vector3(0.5, alto + 0.2, 0.5), "tb")
		Kit.carved(f)
		Kit.frustum(f, Vector3(x, alto + 0.2, 0), Vector2(0.34, 0.34), Vector2(0.08, 0.08), 0.35, true)
	Kit.wall(f)
	f.box(Vector3(largo * 0.5, 0.35, 0), Vector3(largo, 0.5, 0.28), "b")
	Kit.iron(f)
	for y: float in [0.85, alto - 0.25]:
		f.box(Vector3(largo * 0.5, y, 0), Vector3(largo, 0.05, 0.05), "")
	for i in ceili(largo / 0.5):
		var x := (i + 0.5) * 0.5
		for z: float in [0.012, -0.012]:
			var s := signf(z)
			f.tri(Vector3(x - 0.03 * s, 0.6, z), Vector3(x + 0.03 * s, 0.6, z), Vector3(x, alto + 0.1, z))
	f.xf = previo


## Pedestal con un personaje de bronce: héroe civil genérico, de pie.
static func procer(f: F, pie: Vector3, alto: float, lod: int) -> void:
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	var c := Vector2(pie.x, pie.z)
	Kit.moulding(f, c, Vector2(1.1, 1.1), PackedVector2Array([Vector2(1.2, 0.17), Vector2(1.2, 0.4), Vector2(0.8, 0.4), Vector2(0.8, 0.65), Vector2(0.25, 0.65), Vector2(0.25, 1.0), Vector2(0, 1.1), Vector2(0, alto - 0.5), Vector2(0.25, alto - 0.3), Vector2(0.25, alto), Vector2(-1.1, alto)]))
	f.paint(F.Layer.SMOOTH, Figuras.BRONZE, F.Mode.METAL, 170, 95)
	if lod == 0:
		Ordenes.figure(f, Vector3(pie.x, alto, pie.z), 3.0)
	else:
		Kit.turned(f, Vector3(pie.x, alto, pie.z), PackedVector2Array([Vector2(0.5, 0), Vector2(0.45, 2.2), Vector2(0, 3.0)]), 5)
