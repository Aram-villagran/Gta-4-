extends RefCounted
## Sensibilidad del ratón compartida por el giro a pie, el pitch de la cámara
## y el apuntado. La consola la ajusta con `sens <valor>`.

const BASE := 0.0022

static var pitch := BASE
static var aiming := false


## Sensibilidad efectiva: la mitad mientras se apunta (ADS).
static func sensitivity() -> float:
	return pitch * 0.5 if aiming else pitch


static func set_sensitivity(value: float) -> void:
	pitch = clampf(value, 0.0002, 0.02)


static func reset() -> void:
	pitch = BASE
	aiming = false
