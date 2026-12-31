extends RefCounted
## Cortez Building (once pisos de estilo español con remate de arcos y teja) y Bassett
## Tower (art déco escalonado de quince pisos). Frente hacia +Z y planta de media manzana.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")

const CORTEZ := [-21.0, 21.0, -15.0, 15.0]
const CREMA := [F.Layer.ASHLAR, Color(0.98, 0.9, 0.76)]
const DECO := [F.Layer.BRICK_TAN, Color(0.93, 0.8, 0.66)]
const ORO := [F.Layer.SMOOTH, Color(0.62, 0.46, 0.2), F.Mode.METAL, 200, 100]
## Cuerpos escalonados de la Bassett: [caja, arranque, pisos].
const ESCALONES := [
	[[-15.0, 15.0, -17.0, 17.0], 0.0, 8], [[-11.5, 11.5, -13.0, 14.5], 34.05, 4],
	[[-8.0, 8.0, -9.0, 11.5], 47.25, 2], [[-4.6, 4.6, -5.5, 8.0], 54.45, 1],
]


static func cortez(f: F, lod: int) -> void:
	var e := Fachada.estilo(Kit.CAFE, CREMA, Kit.VERDE, Kit.BRONCE, {"base": CREMA, "luz": 0.3})
	Kit.cuerpo(f, lod, {"caja": CORTEZ, "e": e, "pb": 5.85, "pisos": 9, "crujia": 3.4, "vano": 1.5, "pretil": 0.6, "reticula": true})
	var alto := e.duplicate()
	alto["muro"] = CREMA
	Kit.cuerpo(f, lod, {"caja": [-20.4, 20.4, -14.4, 14.4], "e": alto, "y0": 32.85, "pisos": 1, "alto": 4.4, "crujia": 3.4,
		"vano": 1.7, "dintel": 3.4, "hoja": "pareada", "pretil": 0.4, "perfil": Remates.CLASICA})
	_teja(f, [-20.4, 20.4, -14.4, 14.4], 37.6)
	if lod > 0:
		return
	_portada(f)
	Kit.equipos(f, CORTEZ, 38.0, CREMA)
	Kit.tanque(f, Vector3(12.0, 38.6, -4.0))


static func cortez_boxes() -> PackedFloat32Array:
	return Kit.caja(CORTEZ, 38.2)


## Faldón de teja volado alrededor de la corona, con canecillos.
static func _teja(f: F, q: Array, y: float) -> void:
	var home := f.xf
	var base := home * Transform3D(Basis.IDENTITY, Vector3(q[0], 0.0, q[3]))
	for lado in 4:
		f.xf = C.cara(base, q[1] - q[0], q[3] - q[2], lado)
		var largo: float = q[1] - q[0] if lado % 2 == 0 else q[3] - q[2]
		f.paint(F.Layer.ROOF_TILE, Color(0.86, 0.5, 0.36))
		f.ambient(0.95, 1.0)
		f.quad(Vector3(-1.5, y, 1.5), Vector3(largo + 1.5, y, 1.5), Vector3(largo - 1.2, y + 1.5, -1.2), Vector3(1.2, y + 1.5, -1.2))
		f.paint(F.Layer.SMOOTH, Color(0.34, 0.22, 0.14))
		f.ambient(0.5, 0.6)
		f.quad(Vector3(0.0, y - 0.1, 0.0), Vector3(largo, y - 0.1, 0.0), Vector3(largo + 1.5, y - 0.02, 1.5), Vector3(-1.5, y - 0.02, 1.5))
	f.xf = home


## Entrada con arco, columnas salomónicas simplificadas, medallones y nombre.
static func _portada(f: F) -> void:
	var home := f.xf
	f.xf = home * Transform3D(Basis.IDENTITY, Vector3(-3.2, 0.0, 15.35))
	var e := Fachada.estilo(CREMA, CREMA, Kit.VERDE, Kit.BRONCE)
	Vanos.arco(f, e, 0.0, 6.4, 3.2, 7.2, 1.7, 0.6, 10)
	C.pinta(f, CREMA)
	f.ambient(0.8, 1.0)
	C.saliente(f, 0.0, 1.5, 0.0, 3.2, -0.4, 0.0, "lr")
	C.saliente(f, 4.9, 6.4, 0.0, 3.2, -0.4, 0.0, "lr")
	C.saliente(f, -0.3, 6.7, 7.2, 7.6, -0.4, 0.35)
	for x: float in [0.45, 5.95]:
		f.lathe(Vector3(x, 0.0, 0.25), PackedVector2Array([Vector2(0.34, 0.0), Vector2(0.34, 0.4), Vector2(0.22, 0.5), Vector2(0.27, 2.0), Vector2(0.2, 4.6), Vector2(0.34, 5.0), Vector2(0.34, 5.4)]), 8)
	f.xf = home
	Kit.texto(f, Vector3(0.0, 7.85, 15.2), 0.0, "CORTEZ BUILDING", 0.7, Kit.BRONCE)
	for i in 7:
		var p := Vector3(lerpf(-18.0, 18.0, i / 6.0), 5.3, 15.18)
		C.pinta(f, CREMA)
		f.box(p, Vector3(1.0, 1.0, 0.24), "n")
		f.box(p + Vector3(0.0, 0.1, 0.16), Vector3(0.45, 0.6, 0.2), "n")


static func bassett(f: F, lod: int) -> void:
	var e := Fachada.estilo(DECO, Kit.PIEDRA, Color(0.16, 0.14, 0.12), Kit.BRONCE,
		{"base": Kit.PIEDRA, "antepecho": [F.Layer.BRICK_TAN, Color(0.62, 0.48, 0.36)], "luz": 0.32})
	for i in ESCALONES.size():
		var s: Array = ESCALONES[i]
		Kit.cuerpo(f, lod, {"caja": s[0], "e": e, "y0": s[1] if i == 0 else s[1] - 0.2, "pb": 8.85 if i == 0 else 0.0,
			"pisos": s[2], "alto": 3.0 if i == 0 else 3.3, "crujia": 2.9, "vano": 1.35, "reticula": i == 0,
			"dintel": 2.6, "pretil": 1.2 if i == 0 else 0.6, "perfil": Remates.CORDON})
	_corona(f, lod)
	if lod > 0:
		return
	_nervios(f)
	_vestibulo(f)
	Kit.tanque(f, Vector3(-11.5, 33.2, -13.5), 0.9)


static func bassett_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s: Array in ESCALONES:
		out.append_array(Kit.caja(s[0], s[2] * 3.3 + (9.0 if s[1] == 0.0 else 0.6), s[1]))
	out.append_array(Kit.caja([-3.0, 3.0, -3.0, 5.5], 5.0, 58.0))
	return out


## Remate piramidal de terracota con linterna y mástil.
static func _corona(f: F, lod: int) -> void:
	var p := Vector3(0.0, 58.2, 1.2)
	C.pinta(f, Kit.PIEDRA)
	f.ambient(0.8, 1.0)
	for k in 3 if lod == 0 else 1:
		var r := 3.6 - k * 0.95
		f.box(p + Vector3(0.0, 0.9 + k * 1.8, 0.0), Vector3(r * 2.0, 1.8, r * 2.2))
	f.paint(F.Layer.ROOF_TILE, Color(0.3, 0.5, 0.42))
	f.lathe(p + Vector3(0.0, 5.4 if lod == 0 else 1.8, 0.0), PackedVector2Array([Vector2(1.9, 0.0), Vector2(0.0, 3.4)]), 4, TAU, PI * 0.25)
	if lod == 0:
		Remates.antena(f, p + Vector3(0.0, 8.6, 0.0), 6.0)
		f.paint(F.Layer.SMOOTH, Color(1.0, 0.1, 0.05), F.Mode.LAMP, 0, 255)
		f.box(p + Vector3(0.0, 14.7, 0.0), Vector3(0.3, 0.3, 0.3))


## Machones verticales que rebasan cada escalón con puntas de terracota.
static func _nervios(f: F) -> void:
	for i in ESCALONES.size():
		var s: Array = ESCALONES[i]
		var q: Array = s[0]
		var y1: float = s[1] + s[2] * (3.0 if i == 0 else 3.3) + (8.85 if i == 0 else 0.0) + 2.0
		var y0: float = 8.85 if i == 0 else s[1]
		var n := maxi(2, roundi((q[1] - q[0]) / 5.8))
		for k in n + 1:
			var x := lerpf(q[0] + 0.4, q[1] - 0.4, float(k) / n)
			for z: float in [q[3] + 0.12, q[2] - 0.12]:
				C.pinta(f, DECO)
				f.ambient(0.9, 1.0)
				f.box(Vector3(x, (y0 + y1) * 0.5, z), Vector3(0.62, y1 - y0, 0.34))
				C.pinta(f, Kit.PIEDRA)
				f.box(Vector3(x, y1 + 0.35, z), Vector3(0.74, 0.7, 0.5))


## Portada de granito con marquesina de bronce y greca déco.
static func _vestibulo(f: F) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.13, 0.12, 0.13))
	f.ambient(0.7, 1.0)
	for x: float in [-3.4, 3.4]:
		f.box(Vector3(x, 3.6, 17.3), Vector3(1.4, 7.2, 0.7), "bn")
	f.box(Vector3(0.0, 7.0, 17.3), Vector3(8.2, 1.7, 0.8), "n")
	C.pinta(f, ORO)
	f.box(Vector3(0.0, 3.95, 18.2), Vector3(5.4, 0.5, 2.4), "")
	for i in 9:
		f.box(Vector3(-3.6 + i * 0.9, 8.3 + (0.6 - absf(i - 4) * 0.14), 17.42), Vector3(0.34, 1.6 - absf(i - 4) * 0.25, 0.3), "n")
	Kit.texto(f, Vector3(0.0, 6.7, 17.74), 0.0, "BASSETT TOWER", 0.62, Color(0.85, 0.68, 0.34))
