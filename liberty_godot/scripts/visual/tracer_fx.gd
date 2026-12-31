extends RefCounted
## Trazadoras balísticas: una línea fina de 40 ms entre el arma y el punto de impacto.
## Sale de la reserva fija de FxPool.

const FxPool := preload("res://scripts/visual/fx_pool.gd")
const THICKNESS := 0.018


static func spawn(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if FxPool.is_muted() or length < 0.05:
		return
	var side := Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT
	var line := Transform3D(Basis.looking_at(to - from, side), from.lerp(to, 0.5))
	FxPool.shared().tracers.stamp(line.scaled_local(Vector3(THICKNESS, THICKNESS, length)))
