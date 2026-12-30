extends RefCounted
## Atrio de la Catedral: losa de la manzana, plataforma enlosada con escalinatas,
## reja baja entre pilastrones de cantera y arriates secos a los costados y atrás.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")

const GROUND := 0.15
const FLOOR := 0.6
const HALF := 19.0
const FRONT := 45.0
const BACK := -33.0
const GATE := 7.0
const PLOT := Rect2(-37.5, -81.5, 79.0, 133.0)
## Arriates: x, z, medio ancho, medio fondo.
const BEDS: Array[Vector4] = [Vector4(-28, 24, 6, 14), Vector4(-28, -12, 6, 14), Vector4(30, 24, 6.5, 14), Vector4(30, -12, 6.5, 14), Vector4(-17, -58, 14, 16), Vector4(21, -58, 14, 16)]


static func build(forge: Forge) -> void:
	forge.paint(Kit.L.SIDEWALK, Color(0.92, 0.84, 0.78))
	forge.ambient(0.9, 0.9)
	# Dos centímetros sobre el lote que tiende el terreno, para que no compitan los planos.
	_floor(forge, PLOT, GROUND + 0.02)
	forge.paint(Kit.L.ASHLAR, Color(0.86, 0.76, 0.72))
	forge.box(Vector3(0, (GROUND + FLOOR) * 0.5, (FRONT + BACK) * 0.5), Vector3(HALF * 2.0, FLOOR - GROUND, FRONT - BACK))
	Kit.carved(forge)
	for k in 2:
		var top := 0.45 - k * 0.15
		var run := 0.4 * (k + 0.5)
		forge.box(Vector3(0, (GROUND + top) * 0.5, FRONT + run), Vector3(GATE * 2.0 - 0.6, top - GROUND, 0.4), "nb")
		for side: float in [-1.0, 1.0]:
			forge.box(Vector3(side * (HALF + run), (GROUND + top) * 0.5, -8.0), Vector3(0.4, top - GROUND, 8.0), "b")
	for side: float in [-1.0, 1.0]:
		_fence(forge, Vector3(side * GATE, FLOOR, FRONT - 0.3), Vector3(side * (HALF - 0.3), FLOOR, FRONT - 0.3), 3)
		_fence(forge, Vector3(side * (HALF - 0.3), FLOOR, FRONT - 0.3), Vector3(side * (HALF - 0.3), FLOOR, 35.0), 2)
	for bed in BEDS:
		_bed(forge, bed)


static func _floor(forge: Forge, area: Rect2, y: float) -> void:
	var a := area.position
	var b := area.end
	forge.quad(Vector3(a.x, y, b.y), Vector3(b.x, y, b.y), Vector3(b.x, y, a.y), Vector3(a.x, y, a.y))


## Reja de `from` a `to`: rodapié, pilastrones con remate y barrotes de solera por ambas caras.
static func _fence(forge: Forge, from: Vector3, to: Vector3, spans: int) -> void:
	var frame := forge.xf
	var way := (to - from).normalized()
	var length := from.distance_to(to)
	forge.xf = frame * Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), from)
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	forge.box(Vector3(length * 0.5, 0.16, 0), Vector3(length, 0.32, 0.36), "bew")
	for i in spans + 1:
		var foot := Vector3(length * i / spans, 0, 0)
		forge.box(foot + Vector3(0, 0.75, 0), Vector3(0.5, 1.5, 0.5), "bt")
		Kit.frustum(forge, foot + Vector3(0, 1.5, 0), Vector2(0.34, 0.34), Vector2(0.02, 0.02), 0.34)
	Kit.iron(forge)
	for y: float in [0.45, 1.28]:
		forge.box(Vector3(length * 0.5, y, 0), Vector3(length, 0.05, 0.04), "ewb")
	var bars := int(length / 0.5)
	for i in bars:
		var x := length * (i + 0.5) / bars
		forge.quad(Vector3(x - 0.03, 0.32, 0.01), Vector3(x + 0.03, 0.32, 0.01), Vector3(x + 0.02, 1.5, 0.01), Vector3(x - 0.02, 1.5, 0.01))
		forge.quad(Vector3(x + 0.03, 0.32, -0.01), Vector3(x - 0.03, 0.32, -0.01), Vector3(x - 0.02, 1.5, -0.01), Vector3(x + 0.02, 1.5, -0.01))
	forge.xf = frame


static func _bed(forge: Forge, bed: Vector4) -> void:
	Kit.carved(forge)
	forge.ambient(0.6, 1.0)
	var half := Vector2(bed.z, bed.w)
	Kit.moulding(forge, Vector2(bed.x, bed.y), half, PackedVector2Array([Vector2(0.0, GROUND), Vector2(0.0, 0.55), Vector2(-0.4, 0.55)]))
	forge.paint(Kit.L.DIRT, Color(0.74, 0.70, 0.46))
	forge.ambient(0.85, 0.85)
	_floor(forge, Rect2(Vector2(bed.x, bed.y) - half, half * 2.0).grow(-0.4), 0.5)
