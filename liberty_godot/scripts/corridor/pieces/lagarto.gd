extends RefCounted
## Lagarto de fibra de vidrio de la fuente de San Jacinto. El cuerpo es una sucesión
## de anillos sobre un espinazo curvo: así cada uno se dobla distinto con la misma malla.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")

const BACK := Color(0.16, 0.42, 0.20)
const FLANK := Color(0.34, 0.60, 0.26)
const BELLY := Color(0.86, 0.80, 0.50)
const MOUTH := Color(0.78, 0.22, 0.20)
## Semiancho del cuerpo del cuello a la punta de la cola.
const GIRTH: Array[float] = [0.27, 0.36, 0.45, 0.49, 0.46, 0.36, 0.27, 0.20, 0.14, 0.09, 0.02]
const STEP := 0.42
## Hocicos [z, semiancho, semialto] desde la nuca.
const SNOUT: Array[Vector3] = [Vector3(0.0, 0.27, 0.17), Vector3(0.35, 0.30, 0.16), Vector3(0.62, 0.19, 0.10), Vector3(1.05, 0.15, 0.07), Vector3(1.22, 0.16, 0.08), Vector3(1.32, 0.05, 0.03)]


## `at` es la nuca con +Z hacia el hocico. `pitch` da la caída del espinazo en cuello,
## cadera y cola, y `bend` cuánto se enrosca la cola hacia un lado, en radianes.
static func build(forge: Forge, at: Transform3D, pitch: Vector3, bend: float, sides := 8) -> void:
	var spine := _spine(at, pitch, bend)
	var stride := 1 if sides == 8 else 5
	for i in range(0, GIRTH.size() - 1, stride):
		_segment(forge, spine[i], spine[i + stride], GIRTH[i], GIRTH[i + stride], sides)
	if stride > 1:
		_segment(forge, at.translated_local(Vector3(0.0, 0.05, 1.3)), at, 0.12, GIRTH[0], sides)
		return
	_scutes(forge, spine)
	_head(forge, spine[0])
	for side: float in [-1.0, 1.0]:
		_leg(forge, spine[1], side, 0.36, 0.25)
		_leg(forge, spine[4], side, 0.46, -0.3)


static func _spine(at: Transform3D, pitch: Vector3, bend: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var origin := at.origin
	for i in GIRTH.size():
		var t := float(i) / (GIRTH.size() - 1)
		var fall := lerpf(pitch.x, pitch.y, t * 2.0) if t < 0.5 else lerpf(pitch.y, pitch.z, t * 2.0 - 1.0)
		var basis := at.basis * Basis(Vector3.UP, bend * t * t) * Basis(Vector3.RIGHT, fall)
		out.append(Transform3D(basis, origin))
		origin -= basis.z * STEP
	return out


## Anillo aplanado por la panza, visto de frente en sentido antihorario.
static func _ring(frame: Transform3D, wide: float, tall: float, index: int, sides: int) -> Vector3:
	var angle := (index + 0.5) * TAU / sides
	var y := sin(angle) * tall
	return frame * Vector3(cos(angle) * wide, y if y > 0.0 else y * 0.7, 0.0)


static func _segment(forge: Forge, front: Transform3D, rear: Transform3D, wide: float, narrow: float, sides: int) -> void:
	for k in sides:
		var up := sin((k + 1) * TAU / sides)
		var color := BACK if up > 0.5 else (FLANK if up > -0.3 else BELLY)
		forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 0, 70).ambient(clampf(0.75 + up * 0.35, 0.45, 1.0))
		forge.quad(_ring(front, wide, wide * 0.8, k, sides), _ring(rear, narrow, narrow * 0.8, k, sides),
				_ring(rear, narrow, narrow * 0.8, k + 1, sides), _ring(front, wide, wide * 0.8, k + 1, sides))


## Placas del lomo: dos hileras en el tronco que se juntan en la cresta de la cola.
static func _scutes(forge: Forge, spine: Array[Transform3D]) -> void:
	forge.paint(Forge.Layer.SMOOTH, BACK.darkened(0.25), Forge.Mode.METAL, 0, 80).ambient(0.7, 1.0)
	for i in range(0, 9):
		var wide := GIRTH[i]
		for side: float in ([-0.35, 0.35] if i < 6 else [0.0]):
			var foot := Vector3(side * wide, wide * 0.7, 0.0)
			var a := spine[i] * (foot + Vector3(0.0, 0.0, 0.02))
			var b := spine[i] * (foot + Vector3(0.0, 0.0, -0.36))
			var tip := spine[i] * (foot + Vector3(side * 0.2, 0.19 if i < 6 else 0.24, -0.26))
			forge.tri(a, b, tip)
			forge.tri(b, a, tip)


## Fauces abiertas: dos hocicos cerrados con la cara interior roja, dientes y ojos.
static func _head(forge: Forge, at: Transform3D) -> void:
	var upper := at * Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(0.0, 0.08, 0.0))
	var lower := at * Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(0.0, -0.10, 0.0))
	_jaw(forge, upper, 1.0)
	_jaw(forge, lower, -1.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.96, 0.93, 0.82)).ambient(0.8, 1.0)
	for jaw: Transform3D in [upper, lower]:
		var down := -1.0 if jaw == upper else 1.0
		for side: float in [-1.0, 1.0]:
			for i in 4:
				var root := Vector3(side * (0.17 - 0.01 * i), down * 0.03, 0.62 + i * 0.16)
				var tip := jaw * (root + Vector3(0.0, down * 0.13, 0.0))
				forge.tri(jaw * (root + Vector3(0.0, 0.0, -0.05)), jaw * (root + Vector3(0.0, 0.0, 0.05)), tip)
				forge.tri(jaw * (root + Vector3(0.0, 0.0, 0.05)), jaw * (root + Vector3(0.0, 0.0, -0.05)), tip)
	var home := forge.xf
	for side: float in [-1.0, 1.0]:
		forge.xf = home * upper
		forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.70, 0.12), Forge.Mode.METAL, 0, 20)
		forge.lathe(Vector3(side * 0.17, 0.10, 0.36), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.08, 0.09), Vector2(0.0, 0.13)]), 6)
	forge.xf = home


static func _jaw(forge: Forge, frame: Transform3D, up: float) -> void:
	for i in SNOUT.size() - 1:
		var a := SNOUT[i]
		var b := SNOUT[i + 1]
		var near := [Vector3(-a.y, 0.0, a.x), Vector3(-a.y * 0.6, a.z * up, a.x), Vector3(a.y * 0.6, a.z * up, a.x), Vector3(a.y, 0.0, a.x)]
		var far := [Vector3(-b.y, 0.0, b.x), Vector3(-b.y * 0.6, b.z * up, b.x), Vector3(b.y * 0.6, b.z * up, b.x), Vector3(b.y, 0.0, b.x)]
		for k in 4:
			var next := (k + 1) % 4
			var color := MOUTH if k == 3 else (BACK if up > 0.0 else BELLY)
			forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 0, 60).ambient(0.55 if k == 3 else 0.95)
			var quad: Array[Vector3] = [frame * near[k], frame * far[k], frame * far[next], frame * near[next]]
			if up > 0.0:
				quad.reverse()
			forge.quad(quad[0], quad[1], quad[2], quad[3])


static func _leg(forge: Forge, hip: Transform3D, side: float, wide: float, swing: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, FLANK, Forge.Mode.METAL, 0, 80).ambient(0.6, 0.95)
	var root := hip * Vector3(side * wide * 0.7, -0.05, 0.0)
	var knee := hip * Vector3(side * (wide + 0.34), 0.02, swing * 0.5)
	var foot := hip * Vector3(side * (wide + 0.42), -0.42, swing + 0.2)
	forge.beam(root, knee, 0.24, 0.22, hip.basis.y, 0.8)
	forge.beam(knee, foot, 0.18, 0.17, hip.basis.x, 1.5)
