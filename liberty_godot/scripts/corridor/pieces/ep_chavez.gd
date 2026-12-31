extends RefCounted
## Teatro Abraham Chavez: sala circular con techo de ala ancha, como un sombrero, tambor de
## adobe con contrafuertes, vestíbulo acristalado y explanada. Lote de 83 por 133 m.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")

const SALA := Vector3(0.0, 0.0, -24.0)
const ADOBE := [F.Layer.STUCCO, Color(0.82, 0.6, 0.42)]
const COBRE := [F.Layer.SMOOTH, Color(0.5, 0.3, 0.2)]
## Perfil del sombrero: ala levantada, garganta y copa.
const ALA: PackedVector2Array = [Vector2(29.0, 9.2), Vector2(35.5, 9.8), Vector2(39.5, 12.6), Vector2(39.8, 13.2), Vector2(36.0, 11.6), Vector2(29.0, 11.6)]
const COPA: PackedVector2Array = [Vector2(27.0, 11.4), Vector2(24.0, 16.0), Vector2(20.5, 20.4), Vector2(15.0, 23.6), Vector2(7.0, 24.6), Vector2(0.0, 24.0)]


static func build(f: F, lod: int) -> void:
	var gajos: int = [48, 14, 8][lod]
	C.pinta(f, ADOBE)
	f.ambient(0.6, 0.9)
	f.lathe(SALA, PackedVector2Array([Vector2(30.5, 0.0), Vector2(28.5, 9.6)]), gajos)
	C.pinta(f, COBRE)
	f.ambient(0.8, 1.0)
	f.lathe(SALA, ALA if lod == 0 else PackedVector2Array([Vector2(29.0, 9.2), Vector2(39.8, 12.9), Vector2(27.0, 11.6)]), gajos)
	f.lathe(SALA, COPA if lod == 0 else PackedVector2Array([Vector2(27.0, 11.4), Vector2(20.5, 20.4), Vector2(0.0, 24.4)]), gajos)
	if lod > 0:
		return
	_costillas(f)
	_vestibulo(f)
	_explanada(f)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for giro: float in [0.0, PI * 0.25, PI * 0.5, PI * 0.75]:
		out.append_array([SALA.x, 12.0, SALA.z, 24.0, 24.0, 56.0, giro])
	out.append_array(Kit.caja([-10.0, 10.0, 3.0, 11.0], 7.0))
	return out


## Contrafuertes en talud, nervaduras de la copa y cenefa bordada del ala.
static func _costillas(f: F) -> void:
	for i in 24:
		var a := i * TAU / 24.0
		var d := Vector3(sin(a), 0.0, cos(a))
		if d.z < 0.88:
			C.pinta(f, ADOBE)
			f.ambient(0.5, 0.9)
			f.beam(SALA + d * 31.6, SALA + d * 28.8 + Vector3.UP * 9.4, 1.3, 1.6, d, 0.6)
		f.paint(F.Layer.SMOOTH, Color(0.64, 0.42, 0.28), F.Mode.METAL, 90, 130)
		for k in COPA.size() - 2:
			f.beam(SALA + d * COPA[k].x + Vector3.UP * COPA[k].y, SALA + d * COPA[k + 1].x + Vector3.UP * COPA[k + 1].y, 0.35, 0.3)
	for i in 48:
		f.paint(F.Layer.SMOOTH, [Color(0.9, 0.72, 0.36), Color(0.75, 0.24, 0.16)][i % 2])
		f.lathe(SALA, PackedVector2Array([Vector2(36.6, 10.55), Vector2(39.1, 12.3)]), 1, TAU / 48.0, i * TAU / 48.0)
	f.paint(F.Layer.SMOOTH, Color(1.0, 0.78, 0.45), F.Mode.LAMP, 0, 120)
	f.lathe(SALA, PackedVector2Array([Vector2(27.6, 11.62), Vector2(27.5, 12.0)]), 48)


static func _vestibulo(f: F) -> void:
	for i in 9:
		var a0 := lerpf(-0.42, 0.42, i / 9.0)
		var a1 := lerpf(-0.42, 0.42, (i + 1) / 9.0)
		var a := SALA + Vector3(sin(a0), 0.0, cos(a0)) * 34.0
		var b := SALA + Vector3(sin(a1), 0.0, cos(a1)) * 34.0
		f.paint(F.Layer.SMOOTH, Color(0.5, 0.6, 0.62), F.Mode.GLASS, i * 40 % 256, 255)
		f.ambient(0.8, 0.9)
		f.quad(a + Vector3.UP * 0.4, b + Vector3.UP * 0.4, b + Vector3.UP * 7.0, a + Vector3.UP * 7.0)
		f.paint(F.Layer.SMOOTH, Color(0.22, 0.17, 0.13), F.Mode.METAL, 120, 130)
		for y: float in [0.3, 2.9, 7.0]:
			f.beam(a + Vector3.UP * y, b + Vector3.UP * y, 0.3 if y < 7.0 else 0.8, 0.3)
		f.beam(a, a + Vector3.UP * 7.0, 0.2, 0.3, Vector3.BACK)
	C.pinta(f, ADOBE)
	f.box(Vector3(0.0, 7.6, 7.0), Vector3(24.0, 1.4, 7.0), "")
	for lado: float in [-1.0, 1.0]:
		f.beam(SALA + Vector3(lado * 14.6, 0.0, 31.4), SALA + Vector3(lado * 13.4, 9.4, 28.5), 2.4, 4.6, Vector3.BACK, 0.8)
	Kit.texto(f, Vector3(0.0, 7.25, 10.54), 0.0, "ABRAHAM CHAVEZ THEATRE", 0.75, Color(0.96, 0.9, 0.76), true)


## Explanada con franjas, jardineras curvas, espejo de agua y banderolas de concierto.
static func _explanada(f: F) -> void:
	Kit.suelo(f, [-41.5, 41.5, -66.0, 66.0], 0.165, F.Layer.CONCRETE, Color(0.8, 0.72, 0.62))
	for i in 7:
		Kit.suelo(f, [-41.5, 41.5, 14.0 + i * 7.5, 15.2 + i * 7.5], 0.175, F.Layer.ASHLAR, Color(0.74, 0.46, 0.34))
	for lado: float in [-1.0, 1.0]:
		C.pinta(f, ADOBE)
		f.ambient(0.6, 1.0)
		f.box(Vector3(lado * 30.0, 0.5, 40.0), Vector3(8.0, 0.7, 42.0), "bt")
		Kit.suelo(f, [lado * 30.0 - 4.0, lado * 30.0 + 4.0, 19.0, 61.0], 0.83, F.Layer.DIRT, Color(0.42, 0.46, 0.26))
		for k in 4:
			_banderola(f, Vector3(lado * 14.0, 0.15, 22.0 + k * 11.0), k)
	f.paint(F.Layer.SMOOTH, Color(0.18, 0.4, 0.46), F.Mode.METAL, 60, 20)
	f.box(Vector3(0.0, 0.24, 42.0), Vector3(9.0, 0.16, 26.0), "b")


static func _banderola(f: F, p: Vector3, k: int) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.2, 0.2, 0.22), F.Mode.METAL, 120, 130)
	C.barra(f, p, p + Vector3.UP * 7.0, 0.14)
	f.paint(F.Layer.SMOOTH, [Color(0.75, 0.22, 0.16), Color(0.9, 0.62, 0.2), Color(0.14, 0.42, 0.46), Color(0.46, 0.2, 0.42)][k])
	f.box(p + Vector3(0.65, 5.2, 0.0), Vector3(1.1, 2.8, 0.04))


static func anchors() -> Dictionary:
	var out := PackedFloat32Array()
	for k in 4:
		out.append_array([-30.0, 24.0 + k * 11.0, k, 30.0, 24.0 + k * 11.0, k + 2.0])
	return {&"arbol": out, &"banca": PackedFloat32Array([-24.5, 30.0, PI * 0.5, 24.5, 30.0, -PI * 0.5, -24.5, 48.0, PI * 0.5, 24.5, 48.0, -PI * 0.5])}
