extends RefCounted
## Fachadas con vanos hundidos de verdad: muro perforado, mochetas y vidrio al fondo.
## Se trabaja en el marco de la cara: quien llama deja `forge.xf` con X a la derecha,
## Y arriba y Z hacia afuera, y el paño del muro queda en z = 0.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")

const ARC_STEPS := 8

var forge: Forge
var layer := Forge.Layer.STUCCO
var color := Color.WHITE
var glass := Color(0.45, 0.55, 0.62)
## Profundidad del vidrio y fracción de ventanas encendidas de noche.
var depth := 0.3
var lit := 0.4
var _count := 0


func _init(target: Forge, wall_layer: Forge.Layer, wall_color: Color, first := 0) -> void:
	forge = target
	layer = wall_layer
	color = wall_color
	_count = first


## Pone el marco de una cara: `at` es el pie del centro del paño y `yaw` su giro.
static func face(home: Transform3D, at: Vector3, yaw: float) -> Transform3D:
	return home * Transform3D(Basis(Vector3.UP, yaw), at)


## Cuerpo para lod lejanos. FACADE pinta ventanas en todas las caras, así que la azotea
## se cierra aparte con concreto liso.
static func block(target: Forge, wall: Forge.Layer, tone: Color, bay: int, power: int, center: Vector3, size: Vector3) -> void:
	target.paint(wall, tone, Forge.Mode.FACADE, bay, power)
	target.box(center, size, "bt")
	target.paint(Forge.Layer.CONCRETE, Color(0.72, 0.70, 0.67))
	target.box(center, size, "bnswe")


func masonry(low := 1.0, high := 1.0, shade := 0.0) -> void:
	forge.paint(layer, color.darkened(shade)).ambient(low, high)


func wall(x0: float, y0: float, x1: float, y1: float, z := 0.0) -> void:
	forge.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z))


## Vidrio. Encendido o apagado se decide aquí por ventana: el sorteo del shader va
## por franjas de 3 m de altura y dejaría vidrios encendidos a la mitad.
func pane(x0: float, y0: float, x1: float, y1: float, z: float) -> void:
	_count += 1
	var on := fposmod(sin(_count * 12.9898) * 43758.5453, 1.0) < lit
	forge.paint(Forge.Layer.SMOOTH, glass, Forge.Mode.GLASS, _count * 37 % 256, 255 if on else 0)
	forge.ambient(0.6, 0.6)
	wall(x0, y0, x1, y1, z)


## Franja de muro de y0 a y1 con vanos [centro x, ancho, …] entre `sill` y `head`.
func row(x0: float, x1: float, y0: float, y1: float, holes: PackedFloat32Array, sill: float, head: float, low := 1.0) -> void:
	masonry(low, 1.0)
	if sill > y0:
		wall(x0, y0, x1, sill)
	if head < y1:
		wall(x0, head, x1, y1)
	var from := x0
	for i in range(0, holes.size(), 2):
		var left := holes[i] - holes[i + 1] * 0.5
		var right := left + holes[i + 1]
		masonry(low if sill <= y0 else 1.0, 1.0)
		wall(from, sill, left, head)
		from = right
		reveal(left, right, sill, head)
		pane(left, sill, right, head, -depth)
	masonry(low if sill <= y0 else 1.0, 1.0)
	wall(from, sill, x1, head)


## Mochetas, repisón y dintel de un vano rectangular.
func reveal(left: float, right: float, sill: float, head: float) -> void:
	var back := Vector3(0.0, 0.0, -depth)
	var a := Vector3(left, sill, 0.0)
	var b := Vector3(right, sill, 0.0)
	var c := Vector3(right, head, 0.0)
	var d := Vector3(left, head, 0.0)
	masonry(0.7, 0.7, 0.05)
	forge.quad(a, a + back, d + back, d)
	forge.quad(b + back, b, c, c + back)
	forge.quad(d, d + back, c + back, c)
	masonry(1.0, 0.7)
	forge.quad(a, b, b + back, a + back)


## Parteluz en cruz sobre un vano ya hecho.
func bars(left: float, right: float, sill: float, head: float, columns: int, rows: int, width := 0.06) -> void:
	forge.ambient(0.8, 0.8)
	var z := -depth + 0.03
	for i in range(1, columns):
		var x := lerpf(left, right, float(i) / columns)
		wall(x - width * 0.5, sill, x + width * 0.5, head, z)
	for i in range(1, rows):
		var y := lerpf(sill, head, float(i) / rows)
		wall(left, y - width * 0.5, right, y + width * 0.5, z + 0.01)


## Arquería de medio punto: vanos desde y0, arranque del arco en `spring`.
func arcade(x0: float, x1: float, y0: float, y1: float, holes: PackedFloat32Array, spring: float, low := 0.6) -> void:
	var from := x0
	for i in range(0, holes.size(), 2):
		var half := holes[i + 1] * 0.5
		masonry(low, 1.0)
		wall(from, y0, holes[i] - half, y1)
		from = holes[i] + half
		_arch(holes[i], half, y0, spring, y1)
	masonry(low, 1.0)
	wall(from, y0, x1, y1)


func _arch(x: float, half: float, y0: float, spring: float, top: float) -> void:
	var back := Vector3(0.0, 0.0, -depth)
	var foot := Vector3(x - half, y0, 0.0)
	var last := Vector3(x - half, spring, 0.0)
	masonry(0.5, 0.7, 0.05)
	forge.quad(foot, foot + back, last + back, last)
	forge.quad(Vector3(x + half, y0, 0.0) + back, Vector3(x + half, y0, 0.0), Vector3(x + half, spring, 0.0), Vector3(x + half, spring, 0.0) + back)
	var rim: Array[Vector3] = [last]
	for i in range(1, ARC_STEPS + 1):
		var angle := PI - PI * i / ARC_STEPS
		rim.append(Vector3(x + cos(angle) * half, spring + sin(angle) * half, 0.0))
	for i in ARC_STEPS:
		var a := rim[i]
		var b := rim[i + 1]
		masonry(1.0, 1.0)
		forge.quad(a, b, Vector3(b.x, top, 0.0), Vector3(a.x, top, 0.0))
		masonry(0.7, 0.7, 0.08)
		forge.quad(a, a + back, b + back, b)
	pane(x - half, y0, x + half, spring, -depth)
	for i in range(0, ARC_STEPS, 2):
		forge.quad(rim[0].lerp(rim[ARC_STEPS], 0.5) + back, rim[i + 2] + back, rim[i + 1] + back, rim[i] + back)
