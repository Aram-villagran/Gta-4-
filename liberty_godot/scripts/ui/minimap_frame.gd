extends Node2D
## Aro del minimapa. Se dibuja una vez.

const RING := Color(0.93, 0.95, 0.98, 0.9)
const EDGE := Color(0.02, 0.03, 0.04, 0.85)

var radius := 80.0


func _draw() -> void:
	draw_arc(Vector2.ZERO, radius + 1.0, 0.0, TAU, 64, EDGE, 4.5, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, RING, 1.8, true)
