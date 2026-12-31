extends Node2D
## Plano vectorial del corredor en metros (x, z). Se dibuja una sola vez y la
## tarjeta conserva las órdenes: girar o avanzar solo cambia la transformación.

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


## Extremos de una vialidad en el plano (x, z), prolongados `extra` metros.
static func ends(road: Array, extra := 0.0) -> PackedVector2Array:
	var from: float = road[2] - extra
	var to: float = road[3] + extra
	if road[0] == CorridorMap.NS:
		return PackedVector2Array([Vector2(road[1], from), Vector2(road[1], to)])
	return PackedVector2Array([Vector2(from, road[1]), Vector2(to, road[1])])


func _draw() -> void:
	var west := -CorridorMap.X_LIMIT
	draw_rect(Rect2(west, CorridorMap.Z_NORTH, CorridorMap.X_LIMIT * 2.0,
		CorridorMap.Z_BORDER - CorridorMap.Z_NORTH), NORTH_LAND)
	draw_rect(CorridorMap.CHANNEL, CONCRETE)
	for water in CorridorMap.WATER_RECT:
		draw_rect(water, WATER)
	for kind in DRAW_ORDER:
		_draw_class(kind, CASING, CASING_WIDTH)
		_draw_class(kind, FILL[kind], 0.0)
	_draw_border(west)


func _draw_class(kind: int, color: Color, extra: float) -> void:
	var half: float = CorridorMap.HALF[kind]
	for road in CorridorMap.ROADS:
		if road[4] == kind:
			# Media calzada de más cierra las esquinas donde terminan dos calles.
			var line := ends(road, 0.0 if kind == CorridorMap.Road.PUENTE else half)
			draw_line(line[0], line[1], color, (half + extra) * 2.0, true)


func _draw_border(west: float) -> void:
	for i in int(CorridorMap.X_LIMIT * 2.0 / DASH):
		var from := Vector2(west + i * DASH, CorridorMap.Z_BORDER)
		draw_line(from, from + Vector2(DASH, 0.0),
			BORDER_RED if i % 2 == 0 else BORDER_WHITE, BORDER_WIDTH)
