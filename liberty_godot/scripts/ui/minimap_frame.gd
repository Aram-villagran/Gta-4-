extends Node2D
## Aro del minimapa y flecha del jugador, siempre hacia arriba. Se dibuja una vez.

const RING := Color(0.93, 0.95, 0.98, 0.9)
const EDGE := Color(0.02, 0.03, 0.04, 0.85)
const ARROW := Color(1.0, 1.0, 1.0)

var radius := 80.0


func _draw() -> void:
	draw_arc(Vector2.ZERO, radius + 1.0, 0.0, TAU, 64, EDGE, 4.5, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, RING, 1.8, true)
	draw_colored_polygon(_arrow(1.6), EDGE)
	draw_colored_polygon(_arrow(1.1), ARROW)


func _arrow(grow: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2.ONE * grow, 0.0, Vector2.ZERO) \
		* PackedVector2Array([Vector2(0, -8), Vector2(5.5, 6), Vector2(0, 3), Vector2(-5.5, 6)])
