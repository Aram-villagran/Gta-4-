class_name SimClock
extends RefCounted
## Reloj de simulación determinista: avanza solo con el `delta` que le pasa
## el dueño desde su `_process`/`_physics_process`, nunca con el reloj de
## pared. Pausar o frenar la simulación también frena este reloj.

var now_sec := 0.0


func tick(delta: float) -> float:
	now_sec += delta
	return now_sec
