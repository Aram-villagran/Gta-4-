extends RefCounted
## Wells Fargo Plaza de El Paso: veintiún niveles y 92 m de vidrio oscuro cortado por
## franjas claras que de noche se encienden completas. Frente principal hacia +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Base := preload("res://scripts/corridor/pieces/wells_fargo_base.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const WIDE := 44.0
const DEEP := 28.0
## Las cuatro esquinas van remetidas: la planta es una cruz, no un rectángulo.
const NOTCH := 2.0
const FLOORS := 20
const FLOOR_H := 4.0
const FIRST_Y := 8.8
const ROOF_Y := FIRST_Y + FLOORS * FLOOR_H
const PARAPET_Y := 91.2
const GLASS := Color(0.34, 0.36, 0.40)
const FRAME := Color(0.13, 0.13, 0.14)
const BAND := Color(1.0, 0.93, 0.80)
## Apenas arriba del blanco: la franja se lee encendida y conserva su tono y su canto.
const BAND_POWER := 11


static func build(forge: Forge, lod: int) -> void:
	forge.ambient(1.0)
	if lod > 0:
		_far(forge, lod)
		return
	Base.build(forge)
	var home := forge.xf
	for i in 4:
		forge.xf = home * Transform3D(Basis(Vector3.UP, i * PI * 0.5), Vector3.ZERO)
		var edges := _edges(i)
		for edge in edges:
			_bands(forge, edge)
			_curtain(forge, edge, i)
	forge.xf = home
	_crown(forge)
	forge.ambient(1.0)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array([
		0.0, (Base.SOFFIT + PARAPET_Y) * 0.5, 0.0, WIDE + 0.6, PARAPET_Y - Base.SOFFIT, DEEP + 0.6, 0.0])
	out.append_array(Base.boxes())
	return out


## Paños de un lado [x0, x1, z, signo izquierdo, signo derecho]: el principal y los dos
## del remetimiento. Los signos dicen hacia dónde corre cada extremo al desfasar.
static func _edges(side: int) -> Array[PackedFloat32Array]:
	var wide := (WIDE if side % 2 == 0 else DEEP) * 0.5
	var out := (DEEP if side % 2 == 0 else WIDE) * 0.5
	var inner := wide - NOTCH
	return [
		PackedFloat32Array([-inner, inner, out, -1.0, 1.0]),
		PackedFloat32Array([inner, wide, out - NOTCH, 1.0, 1.0]),
		PackedFloat32Array([-wide, -inner, out - NOTCH, -1.0, -1.0]),
	]


## Franja clara de cada losa y aleta metálica que la remata.
static func _bands(forge: Forge, edge: PackedFloat32Array) -> void:
	for f in FLOORS + 1:
		var y := FIRST_Y + f * FLOOR_H
		forge.paint(Forge.Layer.SMOOTH, BAND, Forge.Mode.LAMP, 0, BAND_POWER).ambient(0.95, 1.0)
		_front(forge, edge, y - 0.5, y + 0.55, 0.3)
		forge.paint(Forge.Layer.SMOOTH, FRAME, Forge.Mode.METAL, 180, 110).ambient(0.8)
		_shelf(forge, edge, y - 0.5, 0.0, 0.3, false)
		forge.paint(Forge.Layer.SMOOTH, Color(0.62, 0.62, 0.62), Forge.Mode.METAL, 170, 90).ambient(0.9, 1.0)
		_front(forge, edge, y + 0.55, y + 0.7, 0.55)
		_shelf(forge, edge, y + 0.55, 0.3, 0.55, false)
		_shelf(forge, edge, y + 0.7, 0.0, 0.55, true)


static func _front(forge: Forge, edge: PackedFloat32Array, y0: float, y1: float, out: float) -> void:
	var left := edge[0] + edge[3] * out
	var right := edge[1] + edge[4] * out
	var z := edge[2] + out
	forge.quad(Vector3(left, y0, z), Vector3(right, y0, z), Vector3(right, y1, z), Vector3(left, y1, z))


## Cara horizontal de una franja, entre dos desfases del paño.
static func _shelf(forge: Forge, edge: PackedFloat32Array, y: float, near: float, far: float, up: bool) -> void:
	var a := Vector3(edge[0] + edge[3] * far, y, edge[2] + far)
	var b := Vector3(edge[1] + edge[4] * far, y, edge[2] + far)
	var c := Vector3(edge[1] + edge[4] * near, y, edge[2] + near)
	var d := Vector3(edge[0] + edge[3] * near, y, edge[2] + near)
	if up:
		forge.quad(a, b, c, d)
	else:
		forge.quad(d, c, b, a)


## Muro cortina: un vidrio por módulo y piso, y parteluces de toda la altura.
static func _curtain(forge: Forge, edge: PackedFloat32Array, side: int) -> void:
	var v := Vanos.new(forge, Forge.Layer.SMOOTH, FRAME, side * 401 + int(edge[0]) * 7)
	v.glass = GLASS
	v.lit = 0.14
	var count := maxi(1, roundi((edge[1] - edge[0]) / 2.9))
	var pitch := (edge[1] - edge[0]) / count
	for f in FLOORS:
		var y := FIRST_Y + f * FLOOR_H
		for i in count:
			v.pane(edge[0] + i * pitch, y + 0.5, edge[0] + (i + 1) * pitch, y + FLOOR_H - 0.45, edge[2])
	if count == 1:
		return
	forge.paint(Forge.Layer.SMOOTH, FRAME, Forge.Mode.METAL, 180, 110).ambient(0.85, 1.0)
	for i in count + 1:
		forge.box(Vector3(edge[0] + i * pitch, (FIRST_Y + ROOF_Y) * 0.5, edge[2] + 0.1), Vector3(0.14, ROOF_Y - FIRST_Y, 0.2), "nbt")


## Pretil oscuro con el nombre del edificio, azotea y cuarto de máquinas con persianas.
static func _crown(forge: Forge) -> void:
	var home := forge.xf
	for i in 4:
		forge.xf = home * Transform3D(Basis(Vector3.UP, i * PI * 0.5), Vector3.ZERO)
		forge.paint(Forge.Layer.SMOOTH, FRAME, Forge.Mode.METAL, 150, 120).ambient(0.9, 1.0)
		for edge in _edges(i):
			_front(forge, edge, ROOF_Y + 0.7, PARAPET_Y, 0.1)
			_shelf(forge, edge, PARAPET_Y, -0.35, 0.1, true)
			var inner := PackedFloat32Array([edge[1], edge[0], edge[2], edge[4], edge[3]])
			_front(forge, inner, ROOF_Y + 0.6, PARAPET_Y, -0.35)
		if i % 2 == 0:
			forge.paint(Forge.Layer.SMOOTH, BAND, Forge.Mode.LAMP, 0, 45)
			forge.xf = forge.xf * Transform3D(Basis.IDENTITY, Vector3(0.0, ROOF_Y + 0.95, DEEP * 0.5 + 0.12))
			Letras.write(forge, "WELLS FARGO PLAZA", 1.2, 0.2)
	forge.xf = home
	forge.paint(Forge.Layer.CONCRETE, Color(0.52, 0.51, 0.50)).ambient(0.7)
	forge.box(Vector3(0.0, ROOF_Y + 0.35, 0.0), Vector3(WIDE - NOTCH * 2.0, 0.5, DEEP - 0.4), "bnswe")
	for x: float in [-1.0, 1.0]:
		forge.box(Vector3(x * (WIDE - NOTCH) * 0.5, ROOF_Y + 0.35, 0.0), Vector3(NOTCH, 0.5, DEEP - NOTCH * 2.0), "bnswe")
	forge.paint(Forge.Layer.SHUTTER, Color(0.42, 0.42, 0.43)).ambient(0.6, 1.0)
	forge.box(Vector3(0.0, ROOF_Y + 2.4, 0.0), Vector3(25.0, 3.8, 11.0), "b")
	forge.paint(Forge.Layer.SMOOTH, FRAME, Forge.Mode.METAL, 180, 110).ambient(0.6, 1.0)
	for i in 11:
		forge.box(Vector3(-12.5 + i * 2.5, ROOF_Y + 2.4, 0.0), Vector3(0.18, 3.9, 11.5), "b")
	for x: float in [-9.0, 9.0]:
		forge.beam(Vector3(x, ROOF_Y + 4.2, 0.0), Vector3(x, ROOF_Y + 8.0, 0.0), 0.14, 0.14, Vector3.RIGHT, 0.5)
		forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.08, 0.05), Forge.Mode.LAMP, 0, 90)
		forge.box(Vector3(x, ROOF_Y + 8.1, 0.0), Vector3(0.3, 0.35, 0.3))
		forge.paint(Forge.Layer.SMOOTH, FRAME, Forge.Mode.METAL, 180, 110)


## Silueta: cuerpo de vidrio en cruz y las franjas que lo identifican de lejos.
static func _far(forge: Forge, lod: int) -> void:
	var mid := (Base.SOFFIT + PARAPET_Y) * 0.5
	var tall := PARAPET_Y - Base.SOFFIT
	var glass := Color(0.11, 0.12, 0.14)
	Vanos.block(forge, Forge.Layer.SMOOTH, glass, 29, 70, Vector3(0.0, mid, 0.0), Vector3(WIDE - NOTCH * 2.0, tall, DEEP))
	Vanos.block(forge, Forge.Layer.SMOOTH, glass, 29, 70, Vector3(0.0, mid, 0.0), Vector3(WIDE, tall, DEEP - NOTCH * 2.0))
	forge.paint(Forge.Layer.SMOOTH, BAND, Forge.Mode.GLASS, 0, 255).ambient(0.6)
	forge.box(Vector3(0.0, Base.SOFFIT * 0.5, 0.0), Vector3(34.0, Base.SOFFIT, 18.0), "bt" if lod == 1 else "btwe")
	# De muy lejos queda una franja más alta por cada cuatro pisos.
	var step := 1 if lod == 1 else 4
	forge.paint(Forge.Layer.SMOOTH, BAND, Forge.Mode.LAMP, 0, BAND_POWER).ambient(1.0)
	for f in range(0, FLOORS + 1, step):
		var y := FIRST_Y + f * FLOOR_H
		var high := 1.1 if lod == 1 else 1.9
		forge.box(Vector3(0.0, y, 0.0), Vector3(WIDE - NOTCH * 2.0, high, DEEP + 0.7), "btwe")
		forge.box(Vector3(0.0, y, 0.0), Vector3(WIDE + 0.7, high, DEEP - NOTCH * 2.0), "btns")
	if lod == 2:
		return
	forge.paint(Forge.Layer.SHUTTER, Color(0.42, 0.42, 0.43))
	forge.box(Vector3(0.0, ROOF_Y + 3.1, 0.0), Vector3(25.0, 2.4, 11.0), "b")
	forge.paint(Forge.Layer.CONCRETE, Base.STONE).ambient(0.6, 1.0)
	for spot in Base.columns():
		forge.box(Vector3(spot.x, Base.SOFFIT * 0.5, spot.y), Vector3(1.2, Base.SOFFIT, 1.2), "bt")
