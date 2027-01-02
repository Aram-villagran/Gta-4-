extends RefCounted
## Mirador El Palomar: loma ajardinada con escalinata, terraza de cantera, kiosco de sombra,
## palomas de concreto y la bandera monumental. La escalinata sube desde el sur (+Z).

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Palacio := preload("res://scripts/corridor/pieces/palacio_kit.gd")
const Plaza := preload("res://scripts/corridor/pieces/plaza_kit.gd")

const LOTE := Rect2(-54.0, -92.0, 108.0, 184.5)
const ALTO := 7.5
const CIMA := Rect2(-24.0, -44.0, 48.0, 78.0)
const PIE := Rect2(-46.0, -80.0, 92.0, 127.0)
const PASO := 5.0
const ASTA := Vector3(0, ALTO, -22)
const MASTIL := 46.0
const LIENZO := Vector2(19.0, 11.0)


static func build(f: F, lod: int) -> void:
	if lod < 2:
		Plaza.piso(f, LOTE, lod, 9.0)
	_loma(f, lod)
	_bandera(f, lod)
	if lod >= 2:
		return
	_terraza(f, lod)
	if lod == 0:
		_kiosco(f)
		for p: Vector3 in [Vector3(-13, ALTO + 0.05, 22), Vector3(13, ALTO + 0.05, 22), Vector3(-17, ALTO + 0.05, -8)]:
			_paloma(f, p)


## Taludes de pasto seco con una tajada libre para la escalinata.
static func _loma(f: F, lod: int) -> void:
	var a := PIE
	var b := CIMA
	f.paint(F.Layer.DIRT, Color(0.86, 0.80, 0.52))
	f.ambient(0.9, 1.0)
	var n := 6 if lod == 0 else 2
	for lado in 4:
		var filas: Array[PackedVector3Array] = []
		for k in n + 1:
			var t := float(k) / n
			var r := Rect2(a.position.lerp(b.position, t), a.size.lerp(b.size, t))
			var y := 0.17 + (ALTO - 0.17) * t
			var q := Kit._corners(r.get_center(), r.size * 0.5, y)
			filas.append(PackedVector3Array([q[lado], q[lado].lerp(q[(lado + 1) % 4], 0.33), q[lado].lerp(q[(lado + 1) % 4], 0.67), q[(lado + 1) % 4]]))
		Kit.grid(f, filas)


## Explanada, balaustrada, escalinata de tres tramos y jardineras de arriba.
static func _terraza(f: F, lod: int) -> void:
	f.ambient(0.95, 0.95)
	f.paint(F.Layer.ASHLAR, Color(0.96, 0.82, 0.74))
	Plaza.losa(f, CIMA.grow(0.4), ALTO + 0.06)
	Plaza.escalones(f, -PASO, PASO, CIMA.end.y, ALTO, 44)
	for s: float in [-1.0, 1.0]:
		f.paint(F.Layer.ASHLAR, Kit.CARVED)
		f.ambient(0.7, 1.0)
		var a := Vector3(s * (PASO + 0.4), ALTO + 0.5, CIMA.end.y)
		f.beam(a, Vector3(a.x, 0.7, CIMA.end.y + 15.3), 0.7, 1.4)
	if lod > 0:
		return
	var c := CIMA.grow(-0.4)
	var tramos: Array[Vector4] = [
		Vector4(c.position.x, c.end.y, -PASO - 0.8, c.end.y), Vector4(PASO + 0.8, c.end.y, c.end.x, c.end.y),
		Vector4(c.end.x, c.end.y, c.end.x, c.position.y), Vector4(c.end.x, c.position.y, c.position.x, c.position.y),
		Vector4(c.position.x, c.position.y, c.position.x, c.end.y)]
	for t in tramos:
		_balaustrada(f, Vector2(t.x, t.y), Vector2(t.z, t.w))


static func _balaustrada(f: F, a: Vector2, b: Vector2) -> void:
	var previo := f.xf
	f.xf = previo * Transform3D(Basis(Vector3.UP, -(b - a).angle()), Vector3(a.x, ALTO, a.y))
	var largo := a.distance_to(b)
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	f.box(Vector3(largo * 0.5, 0.2, 0), Vector3(largo, 0.28, 0.4), "b")
	f.box(Vector3(largo * 0.5, 1.02, 0), Vector3(largo, 0.16, 0.42), "")
	for i in ceili(largo / 0.8):
		var pilar := i % 6 == 0
		var w := 0.5 if pilar else 0.2
		f.box(Vector3((i + 0.5) * 0.8, 0.68, 0), Vector3(w, 0.72 if not pilar else 1.0, w * 0.9), "tb" if not pilar else "b")
	f.xf = previo


## Bandera monumental: mástil cónico y lienzo ondeante de tres franjas con escudo.
static func _bandera(f: F, lod: int) -> void:
	Kit.carved(f)
	f.ambient(0.8, 1.0)
	if lod < 2:
		Kit.turned(f, ASTA, PackedVector2Array([Vector2(5.0, 0), Vector2(5.0, 0.5), Vector2(3.4, 0.5), Vector2(3.4, 1.0), Vector2(1.6, 1.2), Vector2(1.3, 2.4), Vector2(0, 2.5)]), 16 if lod == 0 else 6)
	f.paint(F.Layer.SMOOTH, Color(0.90, 0.91, 0.92), F.Mode.METAL, 90, 60)
	Kit.turned(f, ASTA, PackedVector2Array([Vector2(0.55, 0), Vector2(0.2, MASTIL), Vector2(0.45, MASTIL + 0.2), Vector2(0.4, MASTIL + 0.8), Vector2(0, MASTIL + 1.0)]), 8 if lod == 0 else 4)
	var n := 6 if lod == 0 else 2
	var colores: Array[Color] = [Color(0.02, 0.36, 0.20), Color(0.93, 0.93, 0.90), Color(0.74, 0.06, 0.10)]
	for k in 3:
		f.paint(F.Layer.SMOOTH, colores[k])
		for cara: float in [1.0, -1.0]:
			var filas: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
			for i in n + 1:
				var u := (k + float(i if cara > 0.0 else n - i) / n) / 3.0
				var z := sin(u * 7.5) * 1.1 * u + cara * 0.02
				var x := 0.3 + u * LIENZO.x
				var y := ASTA.y + MASTIL - 0.4 - u * 1.6
				filas[0].append(Vector3(x, y - LIENZO.y, ASTA.z + z))
				filas[1].append(Vector3(x, y, ASTA.z + z))
			Kit.grid(f, filas)
	if lod == 0:
		f.paint(F.Layer.SMOOTH, Color(0.45, 0.30, 0.12))
		var medio := Vector3(0.3 + LIENZO.x * 0.5, ASTA.y + MASTIL - 1.2 - LIENZO.y * 0.5, ASTA.z + sin(3.75) * 0.55)
		Kit.disc(f, Vector2(medio.x, medio.y), medio.z + 0.35, 1.7, 14)


## Sombra de concreto sobre ocho pilares con techo de abanico.
static func _kiosco(f: F) -> void:
	var c := Vector3(14, ALTO, 2)
	Kit.carved(f)
	f.ambient(0.7, 1.0)
	Kit.turned(f, c, PackedVector2Array([Vector2(5.2, 0), Vector2(5.2, 0.4), Vector2(0, 0.42)]), 16)
	for i in 8:
		var g := TAU * i / 8.0
		Kit.turned(f, c + Vector3(cos(g) * 4.4, 0.4, sin(g) * 4.4), PackedVector2Array([Vector2(0.24, 0), Vector2(0.18, 0.4), Vector2(0.15, 3.0), Vector2(0.3, 3.3)]), 6)
	f.paint(F.Layer.ROOF_TILE, Color(0.80, 0.46, 0.32))
	Kit.turned(f, c, PackedVector2Array([Vector2(4.2, 3.6), Vector2(5.6, 3.6), Vector2(5.6, 3.8), Vector2(3.0, 5.0), Vector2(0.6, 6.4), Vector2(0, 7.2)]), 16)


## Paloma de concreto sobre su base: cuerpo torneado, alas y cola.
static func _paloma(f: F, p: Vector3) -> void:
	Kit.carved(f)
	f.box(p + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.6), "b")
	f.paint(F.Layer.SMOOTH, Color(0.93, 0.92, 0.88))
	Kit.turned(f, p + Vector3(0, 1.2, 0), PackedVector2Array([Vector2(0.25, 0), Vector2(0.75, 0.6), Vector2(0.7, 1.3), Vector2(0.32, 1.9), Vector2(0.36, 2.2), Vector2(0.2, 2.5), Vector2(0, 2.55)]), 10)
	for s: float in [-1.0, 1.0]:
		var a := p + Vector3(s * 0.5, 2.6, 0.1)
		var b := p + Vector3(s * 2.4, 4.2, -0.5)
		var c := p + Vector3(s * 0.6, 1.8, -0.7)
		f.tri(a, b, c)
		f.tri(a, c, b)
	f.tri(p + Vector3(-0.6, 1.4, -1.9), p + Vector3(0, 1.9, -0.4), p + Vector3(0.6, 1.4, -1.9))
	f.tri(p + Vector3(0.6, 1.4, -1.9), p + Vector3(0, 1.9, -0.4), p + Vector3(-0.6, 1.4, -1.9))


static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var arboles := PackedFloat32Array()
	var faroles := PackedFloat32Array()
	for s: float in [-1.0, 1.0]:
		for z: float in [-84.0, -62.0, -40.0, -18.0, 4.0, 26.0, 48.0, 70.0]:
			arboles.append_array([s * 50.0, z, z])
		for z: float in [62.0, 76.0]:
			faroles.append_array([s * 8.0, z, 0.0])
		arboles.append_array([s * 20.0, 74.0, s, s * 34.0, 80.0, 2.0])
	return {&"arbol": arboles, &"farol": faroles}


## Mobiliario ligero del atrio bajo, fuera de la loma: bancas, botes y faroles.
static func furniture() -> Dictionary[StringName, PackedFloat32Array]:
	var seats := PackedFloat32Array([-28.0, 56.0, PI, 28.0, 56.0, PI, -40.0, 86.0, PI, 40.0, 86.0, PI])
	var bins := PackedFloat32Array([-30.2, 56.0, 0.0, 25.8, 56.0, 0.0, -42.2, 86.0, 0.0, 37.8, 86.0, 0.0])
	var lamps := PackedFloat32Array([-44.0, 62.0, 0.0, 44.0, 62.0, 0.0, -44.0, 88.0, 0.0, 44.0, 88.0, 0.0])
	return {&"banca": seats, &"bote": bins, &"farol_colonial": lamps}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var c := LOTE.get_center()
	var m := CIMA.get_center()
	Palacio.caja(out, Vector3(c.x, 0, c.y), Vector3(LOTE.size.x, 0.34, LOTE.size.y))
	Palacio.caja(out, Vector3(m.x, ALTO * 0.5, m.y), Vector3(CIMA.size.x + 0.8, ALTO, CIMA.size.y + 0.8))
	# La escalinata y los taludes suben por 28 escalones de 0.27 m: el jugador trepa hasta 0.28.
	for i in range(1, 28):
		var t := i / 28.0
		var r := Rect2(PIE.position.lerp(CIMA.position, t), PIE.size.lerp(CIMA.size, t))
		var alto := ALTO * t
		Palacio.caja(out, Vector3(r.get_center().x, alto * 0.5, r.get_center().y), Vector3(r.size.x, alto, r.size.y))
	Palacio.caja(out, ASTA + Vector3(0, 0.5, 0), Vector3(6.0, 1.1, 6.0))
	return out
