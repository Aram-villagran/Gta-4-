extends RefCounted
## Murales originales de Segundo Barrio y del malecón: tres composiciones de formas planas
## (sierra con sol, jardín de magueyes, listones con aves) sobre el muro vigente.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")

const NOCHE := Color(0.1, 0.13, 0.32)
const FUEGO: Array[Color] = [Color(0.86, 0.24, 0.13), Color(0.95, 0.5, 0.12), Color(0.98, 0.78, 0.24)]
const AGUA: Array[Color] = [Color(0.06, 0.33, 0.42), Color(0.1, 0.52, 0.56), Color(0.4, 0.76, 0.7)]
const VERDES: Array[Color] = [Color(0.12, 0.36, 0.22), Color(0.3, 0.55, 0.26), Color(0.55, 0.7, 0.36)]
const PASO := 0.004


## Pinta el rectángulo x0..x1, y0..y1 un pelo delante del plano z.
static func pinta(f: F, x0: float, x1: float, y0: float, y1: float, z: float, semilla: int) -> void:
	f.ambient(0.85, 1.0)
	match absi(semilla) % 3:
		0: _sierra(f, x0, x1, y0, y1, z)
		1: _jardin(f, x0, x1, y0, y1, z)
		_: _listones(f, x0, x1, y0, y1, z)


static func _color(f: F, c: Color) -> void:
	f.paint(F.Layer.STUCCO, c)


static func _disco(f: F, c: Vector3, r: float, lados := 14) -> void:
	for i in lados:
		var a := i * TAU / lados
		var b := (i + 1) * TAU / lados
		f.tri(c, c + Vector3(cos(a), sin(a), 0.0) * r, c + Vector3(cos(b), sin(b), 0.0) * r)


static func _sol(f: F, c: Vector3, r: float) -> void:
	for i in 14:
		var a := i * TAU / 14.0
		var lado := Vector3(-sin(a), cos(a), 0.0) * r * 0.2
		var dir := Vector3(cos(a), sin(a), 0.0)
		_color(f, FUEGO[1 + i % 2])
		f.tri(c + dir * r - lado, c + dir * r * (1.5 if i % 2 == 0 else 1.3), c + dir * r + lado)
	for k in 3:
		_color(f, FUEGO[k])
		_disco(f, c + Vector3(0.0, 0.0, PASO * (k + 1)), r * (1.02 - k * 0.27))


static func _sierra(f: F, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	var h := y1 - y0
	var w := x1 - x0
	for k in 4:
		_color(f, [Color(0.93, 0.45, 0.2), Color(0.9, 0.32, 0.27), Color(0.55, 0.2, 0.42), NOCHE][k])
		C.pano(f, x0, x1, y0 + h * k * 0.25, y0 + h * (k + 1) * 0.25, z)
	var r := minf(h * 0.24, w * 0.16)
	_sol(f, Vector3(x0 + w * 0.62, y0 + h * 0.62, z + PASO), r)
	for capa in 3:
		_color(f, [Color(0.36, 0.17, 0.38), Color(0.2, 0.2, 0.42), AGUA[0]][capa])
		var n := 4 + capa
		for i in n:
			var a := x0 + w * i / n
			var b := x0 + w * (i + 1) / n
			var pico := y0 + h * (0.56 - capa * 0.15) * (0.75 + 0.25 * sin(i * 2.4 + capa))
			var zz := z + PASO * (5 + capa)
			f.quad(Vector3(a, y0, zz), Vector3(b, y0, zz), Vector3(b, y0 + h * 0.16, zz), Vector3(a, y0 + h * 0.16, zz))
			f.tri(Vector3(a, y0 + h * 0.16, zz), Vector3(b, y0 + h * 0.16, zz), Vector3(lerpf(a, b, 0.45), pico, zz))
	for k in 3:
		_color(f, AGUA[k])
		C.pano(f, x0, x1, y0 + h * 0.035 * k, y0 + h * 0.035 * (k + 1), z + PASO * 9)


static func _maguey(f: F, p: Vector3, r: float) -> void:
	for i in 9:
		var a := lerpf(0.12, PI - 0.12, i / 8.0)
		var dir := Vector3(cos(a), sin(a), 0.0)
		var lado := Vector3(-sin(a), cos(a), 0.0) * r * 0.11
		_color(f, VERDES[i % 3])
		var medio := p + dir * r * 0.5 + Vector3(0.0, 0.0, PASO * (i % 3))
		f.tri(p, medio - lado, medio + lado)
		f.tri(medio - lado, p + dir * r + Vector3(0.0, 0.0, PASO * (i % 3)), medio + lado)


static func _jardin(f: F, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	var h := y1 - y0
	_color(f, AGUA[1])
	C.pano(f, x0, x1, y0, y1, z)
	_color(f, FUEGO[2])
	C.pano(f, x0, x1, y0, y0 + h * 0.18, z + PASO)
	var n := maxi(1, roundi((x1 - x0) / (h * 0.95)))
	for i in n:
		var c := Vector3(lerpf(x0, x1, (i + 0.5) / n), 0.0, z + PASO * 2)
		if i % 2 == 0:
			_maguey(f, c + Vector3(0.0, y0 + h * 0.08, 0.0), h * 0.5)
			continue
		_color(f, VERDES[0])
		C.pano(f, c.x - h * 0.02, c.x + h * 0.02, y0 + h * 0.06, y0 + h * 0.55, z + PASO * 2)
		_sol(f, c + Vector3(0.0, y0 + h * 0.62, PASO), h * 0.18)
	for i in n * 2:
		_color(f, [FUEGO[0], Color(0.9, 0.9, 0.82)][i % 2])
		_disco(f, Vector3(lerpf(x0, x1, (i + 0.5) / (n * 2)), y1 - h * 0.09, z + PASO), h * 0.05, 7)


static func _listones(f: F, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	var h := y1 - y0
	_color(f, NOCHE)
	C.pano(f, x0, x1, y0, y1, z)
	var n := 12
	for k in 5:
		_color(f, [FUEGO[0], FUEGO[1], FUEGO[2], AGUA[2], AGUA[1]][k])
		for i in n:
			var a := x0 + (x1 - x0) * i / n
			var b := x0 + (x1 - x0) * (i + 1) / n
			var ya := y0 + h * (0.12 + k * 0.1 + 0.12 * sin(i * 0.9))
			var yb := y0 + h * (0.12 + k * 0.1 + 0.12 * sin((i + 1) * 0.9))
			var zz := z + PASO * (1 + k % 2)
			f.quad(Vector3(a, ya, zz), Vector3(b, yb, zz), Vector3(b, yb + h * 0.1, zz), Vector3(a, ya + h * 0.1, zz))
	for i in 4:
		var c := Vector3(lerpf(x0, x1, 0.16 + i * 0.22), y0 + h * (0.78 + 0.08 * sin(i * 2.1)), z + PASO * 3)
		var r := h * 0.13
		_color(f, Color(0.95, 0.93, 0.86))
		f.tri(c, c + Vector3(r * 1.5, r * 0.8, 0.0), c + Vector3(r * 0.4, r * 0.15, 0.0))
		f.tri(c, c + Vector3(-r * 0.4, r * 0.15, 0.0), c + Vector3(-r * 1.5, r * 0.8, 0.0))
		f.tri(c + Vector3(-r * 0.4, r * 0.15, 0.0), c + Vector3(0.0, -r * 0.35, 0.0), c + Vector3(r * 0.4, r * 0.15, 0.0))
