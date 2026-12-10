extends RefCounted
## Mandos del jugador para el patrullero (police_patrol.gd). Mientras lo conduce
## la IA de persecución no corre: los pedales salen de DriveControls por la
## misma vía que el banco de pruebas (set_input_override). Al bajar se sueltan
## los pedales y el coche queda aparcado, sin volver a perseguir a nadie.

const DriveControls := preload("res://scripts/vehicle/drive_controls.gd")


## Una lectura por tick físico; sin asignaciones (solo floats y bools).
static func read(patrol) -> void:
	if GlobalSignals.ui_blocking:
		patrol.set_input_override(0.0, false, 0.0)
		return
	patrol.set_input_override(DriveControls.throttle(),
		DriveControls.braking() or DriveControls.handbrake(), DriveControls.steer())


## Setter de `controlled`: al soltarlo, pedales a cero y la IA sigue apagada.
static func on_control(patrol, value: bool) -> void:
	if not value:
		patrol.set_input_override(0.0, false, 0.0)
