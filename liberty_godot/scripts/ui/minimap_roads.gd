extends Node2D
## Plano vectorial del corredor en metros (x, z), en una sola malla con color por vértice:
## una orden de dibujo. Girar o avanzar solo cambia la transformación.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")

const NORTH_LAND := Color(0.13, 0.17, 0.24)
const CONCRETE := Color(0.36, 0.37, 0.38)
const WATER := Color(0.16, 0.47, 0.78)
const CASING := Color(0.03, 0.04, 0.05)
const CASING_WIDTH := 3.0
const BORDER_RED := Color(1.0, 0.22, 0.2)
const BORDER_WHITE := Color(1.0, 1.0, 1.0)
const BORDER_WIDTH := 7.0
const DASH := 25.0
## Metros en que se desvanece la orilla de cada vialidad: menos de un píxel a pie.
const FEATHER := 1.5
## Color por clase: calle, avenida, carretera, interestatal y puente.
const FILL: Array[Color] = [
	Color(0.62, 0.66, 0.71),
	Color(0.93, 0.94, 0.96),
	Color(1.0, 0.76, 0.24),
	Color(0.45, 0.72, 1.0),
	Color(0.97, 0.90, 0.72),
]
## De menor a mayor jerarquía: la vía principal tapa a la secundaria en el cruce.
const DRAW_ORDER: Array[int] = [
	CorridorMap.Road.CALLE, CorridorMap.Road.AVENIDA, CorridorMap.Road.INTERESTATAL,
	CorridorMap.Road.CARRETERA, CorridorMap.Road.PUENTE,
]

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _mesh: ArrayMesh = null


## Extremos de una vialidad en el plano (x, z), prolongados `extra` metros.
static func ends(road: Array, extra := 0.0) -> PackedVector2Array:
	var from: float = road[2] - extra
	var to: float = road[3] + extra
	if road[0] == CorridorMap.NS:
		return PackedVector2Array([Vector2(road[1], from), Vector2(road[1], to)])
	return PackedVector2Array([Vector2(from, road[1]), Vector2(to, road[1])])


func _ready() -> void:
	var land := Rect2(-CorridorMap.X_LIMIT, CorridorMap.Z_NORTH, CorridorMap.X_LIMIT * 2.0,
		CorridorMap.Z_BORDER - CorridorMap.Z_NORTH)
	_add_rect(land, NORTH_LAND)
	_add_rect(CorridorMap.CHANNEL, CONCRETE)
	for water in CorridorMap.WATER_RECT:
		_add_rect(water, WATER)
	for kind in DRAW_ORDER:
		_add_class(kind, CASING, CASING_WIDTH)
		_add_class(kind, FILL[kind], 0.0)
	for i in int(CorridorMap.X_LIMIT * 2.0 / DASH):
		_add_rect(Rect2(i * DASH - CorridorMap.X_LIMIT, CorridorMap.Z_BORDER - BORDER_WIDTH * 0.5,
			DASH, BORDER_WIDTH), BORDER_RED if i % 2 == 0 else BORDER_WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _draw() -> void:
	draw_mesh(_mesh, null)


func _add_class(kind: int, color: Color, extra: float) -> void:
	var half: float = CorridorMap.HALF[kind]
	for road in CorridorMap.ROADS:
		if road[4] == kind:
			# Media calzada de más cierra las esquinas donde terminan dos calles.
			var line := ends(road, 0.0 if kind == CorridorMap.Road.PUENTE else half)
			_add_line(line[0], line[1], half + extra, color)


func _add_line(from: Vector2, to: Vector2, half: float, color: Color) -> void:
	var side := (to - from).orthogonal().normalized()
	var core := side * (half - FEATHER * 0.5)
	var rim := side * (half + FEATHER * 0.5)
	var clear := Color(color, 0.0)
	_add_quad(from - core, from + core, to + core, to - core, color, color)
	_add_quad(from + core, from + rim, to + rim, to + core, color, clear)
	_add_quad(from - core, from - rim, to - rim, to - core, color, clear)


func _add_rect(area: Rect2, color: Color) -> void:
	_add_quad(area.position, area.position + Vector2(area.size.x, 0.0), area.end,
		area.position + Vector2(0.0, area.size.y), color, color)


## a y d llevan el primer color, b y c el segundo.
func _add_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, near: Color, far: Color) -> void:
	var first := _points.size()
	_points.append_array([a, b, c, d])
	_colors.append_array([near, far, far, near])
	for corner: int in [0, 1, 2, 0, 2, 3]:
		_indices.append(first + corner)
