extends RefCounted
## Piezas con normales suaves para plantas y postes: varas, abanicos y copas.
##
## shortcut: `MeshForge` solo calcula normales planas, así que aquí se escriben vértices
## con `_vertex` e `_indices`. Cambiar a un método público cuando la fragua lo ofrezca.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
## Las caras de abajo de una hoja reciben la normal del follaje y no la suya: con la
## propia quedarían negras, porque el material es opaco y no deja pasar luz.
const LIFT := 0.55


static func punto(forge: Forge, p: Vector3, normal: Vector3, uv: Vector2, ao: float) -> int:
	forge._vertex(forge.xf * p, (forge.xf.basis * normal).normalized(), uv, ao)
	return forge.vertex_count() - 1


## Hoja convexa de dos vistas. `puntos[0]` es el pecíolo, los demás la orilla en orden.
static func abanico(forge: Forge, puntos: PackedVector3Array, centro: Vector3, bajo: float = 0.55, alto: float = 1.0) -> void:
	var base := forge.vertex_count()
	for i: int in puntos.size():
		var p := puntos[i]
		var normal := (p - centro).normalized() + Vector3.UP * LIFT
		punto(forge, p, normal, Vector2(p.x + p.z, p.y), bajo if i == 0 else alto)
	for i: int in range(1, puntos.size() - 1):
		forge._indices.append_array([base, base + i, base + i + 1, base, base + i + 1, base + i])


## Hoja de cuatro puntos: nace en `raiz`, abre a `ancho` y termina en `punta`.
static func hoja(forge: Forge, raiz: Vector3, punta: Vector3, ancho: float, centro: Vector3, giro: float = 0.0) -> void:
	var eje := (punta - raiz).normalized()
	var lado := eje.cross(Vector3.UP if absf(eje.y) < 0.95 else Vector3.RIGHT).normalized().rotated(eje, giro) * ancho * 0.5
	var medio := raiz.lerp(punta, 0.45)
	abanico(forge, PackedVector3Array([raiz, medio + lado, punta, medio - lado]), centro)


## Tubo que sigue una lista de puntos. Un radio final de 0 lo cierra en punta.
static func vara(forge: Forge, puntos: PackedVector3Array, radios: PackedFloat32Array, lados: int = 4) -> void:
	var base := forge.vertex_count()
	var last := puntos.size() - 1
	var largo := 0.0
	for k: int in puntos.size():
		var eje := (puntos[mini(k + 1, last)] - puntos[maxi(k - 1, 0)]).normalized()
		var u := eje.cross(Vector3.FORWARD if absf(eje.z) < 0.9 else Vector3.RIGHT).normalized()
		var v := eje.cross(u)
		largo += puntos[k].distance_to(puntos[maxi(k - 1, 0)])
		if radios[k] <= 0.0:
			punto(forge, puntos[k], eje, Vector2(0.0, -largo), 1.0)
			continue
		for i: int in lados:
			var angle := TAU * i / lados
			var out := u * cos(angle) + v * sin(angle)
			punto(forge, puntos[k] + out * radios[k], out, Vector2(angle * radios[0], -largo), forge.ao_low if k == 0 else forge.ao_high)
	for k: int in last:
		_anillo(forge, base + k * lados, lados, radios[k + 1] <= 0.0)


## Une un anillo con el siguiente, o con la punta si el tubo se cierra.
static func _anillo(forge: Forge, base: int, lados: int, punta: bool) -> void:
	for i: int in lados:
		var a := base + i
		var b := base + (i + 1) % lados
		if punta:
			forge._indices.append_array([a, base + lados, b])
		else:
			forge._indices.append_array([a, a + lados, b, b, a + lados, b + lados])


## Masa de follaje: dos anillos abollados y dos polos. Da cuerpo a la copa y encima van
## las hojas sueltas que rompen el contorno.
static func copa(forge: Forge, centro: Vector3, radio: Vector3, semilla: float) -> void:
	const LADOS := 6
	var base := forge.vertex_count()
	punto(forge, centro - Vector3.UP * radio.y * 0.7, Vector3.DOWN + Vector3.UP * LIFT, Vector2.ZERO, 0.4)
	for ring: int in 2:
		for i: int in LADOS:
			var angle := TAU * (i + ring * 0.5) / LADOS + semilla
			var bulto := 0.82 + 0.36 * ruido(semilla + ring * 7.0 + i)
			var dir := Vector3(cos(angle), -0.28 if ring == 0 else 0.55, sin(angle))
			var ancho := bulto if ring == 0 else bulto * 0.82
			punto(forge, centro + dir * radio * Vector3(ancho, 1.0, ancho), dir + Vector3.UP * LIFT, Vector2(angle, dir.y), 0.6 if ring == 0 else 0.92)
	punto(forge, centro + Vector3.UP * radio.y, Vector3.UP, Vector2.ZERO, 1.0)
	var top := base + 1 + LADOS * 2
	for i: int in LADOS:
		var a := base + 1 + i
		var b := base + 1 + (i + 1) % LADOS
		forge._indices.append_array([base, b, a, b, b + LADOS, a, a, b + LADOS, a + LADOS, b + LADOS, top, a + LADOS])


## Número estable entre 0 y 1.
static func ruido(x: float) -> float:
	return absf(fposmod(sin(x * 12.9898 + 4.1) * 43758.547, 1.0))


## Dirección repartida de manera pareja sobre una esfera (espiral áurea).
static func rumbo(i: int, total: int, desde: float = -0.2) -> Vector3:
	var y := lerpf(desde, 1.0, (i + 0.5) / total)
	var r := sqrt(maxf(0.0, 1.0 - y * y))
	return Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r)
