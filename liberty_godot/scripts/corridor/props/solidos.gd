extends RefCounted
## Caras planas que comparten vértices: discos, perfiles extruidos y tapas. Cuestan la
## mitad que `MeshForge.polygon`, que repite los tres vértices de cada triángulo.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")


## Polígono convexo y plano, antihorario visto desde donde apunta `normal`.
static func cara(forge: Forge, puntos: PackedVector3Array, normal: Vector3) -> void:
	var base := forge.vertex_count()
	var u := Vector3.UP.cross(normal) if absf(normal.y) < 0.9 else Vector3.RIGHT
	for p: Vector3 in puntos:
		Hojas.punto(forge, p, normal, Vector2(p.dot(u), -p.y if absf(normal.y) < 0.9 else p.z), forge.ao_high)
	for i: int in range(1, puntos.size() - 1):
		forge._indices.append_array([base, base + i + 1, base + i])


## Disco vertical que mira a +Z o a -Z.
static func disco(forge: Forge, centro: Vector3, radio: float, lados: int, frente: float = 1.0) -> void:
	var puntos := PackedVector3Array()
	for i: int in lados:
		var angle := TAU * (i + 0.5) / lados
		puntos.append(centro + Vector3(cos(angle) * frente, sin(angle), 0.0) * radio)
	cara(forge, puntos, Vector3(0.0, 0.0, frente))


## Perfil convexo (z, y) extruido de x0 a x1. Los puntos van antihorarios vistos desde
## +X: con el frente a la izquierda, se baja por el frente y se sube por atrás.
static func perfil(forge: Forge, puntos: PackedVector2Array, x0: float, x1: float) -> void:
	var este := PackedVector3Array()
	var oeste := PackedVector3Array()
	for i: int in puntos.size():
		var p := puntos[i]
		var q := puntos[(i + 1) % puntos.size()]
		forge.quad(Vector3(x0, q.y, q.x), Vector3(x1, q.y, q.x), Vector3(x1, p.y, p.x), Vector3(x0, p.y, p.x))
		este.append(Vector3(x1, p.y, p.x))
		oeste.append(Vector3(x0, p.y, p.x))
	oeste.reverse()
	cara(forge, este, Vector3.RIGHT)
	cara(forge, oeste, Vector3.LEFT)
