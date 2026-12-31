extends RefCounted
## Decide cuándo recordar "E — Bajar del vehículo": unos segundos al subir y
## cada vez que el coche se detiene, nunca en marcha.

const SHOW_TIME := 4.0
const HIDE_KMH := 5.0
## Se rearma al quedar casi parado, así no parpadea en tráfico lento.
const STOP_KMH := 1.0

var _left := 0.0
var _moving := false


func board() -> void:
	_left = SHOW_TIME
	_moving = false


func step(delta: float, kmh: float) -> bool:
	var speed := absf(kmh)
	if speed > HIDE_KMH:
		_moving = true
		_left = 0.0
		return false
	if _moving and speed < STOP_KMH:
		board()
	_left = maxf(_left - delta, 0.0)
	return _left > 0.0


static func kmh_of(vehicle: Node) -> float:
	return vehicle.speed_kmh() if vehicle.has_method(&"speed_kmh") else 0.0
