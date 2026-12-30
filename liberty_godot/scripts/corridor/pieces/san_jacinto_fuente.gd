extends RefCounted
## Centro de la Plaza San Jacinto: el estanque de los lagartos, sus chorros y la
## carpa tensada que le da sombra.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Lagarto := preload("res://scripts/corridor/pieces/lagarto.gd")

const FLOOR := 0.17
const POOL := 7.4
const WATER := 0.46
## Carpa: puntas a 11 m del centro, cuatro altas en mástil y cuatro bajas atadas al piso.
const SAIL := 11.0
const STEEL := Color(0.80, 0.81, 0.82)


static func build(forge: Forge) -> void:
	_pool(forge)
	lizards(forge, 8)
	_jets(forge)
	_membrane(forge, 24, 3)
	_rigging(forge)


## Cuatro lagartos salen hacia los andadores diagonales y uno se alza sobre la pila.
static func lizards(forge: Forge, sides: int) -> void:
	for i in 4:
		var turn := Basis(Vector3.UP, (i + 0.5) * PI * 0.5 + (0.22 if i % 2 == 0 else -0.16))
		var nape := Transform3D(turn, turn * Vector3(0.5, 1.62 + 0.18 * (i % 3), 3.5))
		Lagarto.build(forge, nape, Vector3(-0.55, -0.12, 0.5), 1.9 if i % 2 == 0 else -1.7, sides)
	var top := Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.2, 4.3, 0.75))
	Lagarto.build(forge, top, Vector3(-0.95, -1.2, 0.1), 2.2, sides)


static func _pool(forge: Forge) -> void:
	var foot := Vector3.ZERO
	forge.paint(Forge.Layer.CONCRETE, Color(0.86, 0.80, 0.72)).ambient(0.5, 0.95)
	forge.lathe(foot, PackedVector2Array([Vector2(POOL + 0.45, FLOOR), Vector2(POOL + 0.45, 0.52)]), 32)
	forge.ambient(1.0)
	forge.lathe(foot, PackedVector2Array([
		Vector2(POOL + 0.6, 0.52), Vector2(POOL + 0.6, 0.64), Vector2(POOL - 0.05, 0.64), Vector2(POOL - 0.05, 0.3)]), 32)
	forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.24, 0.25), Forge.Mode.METAL, 40, 14).ambient(0.85)
	ring(forge, POOL, 0.0, WATER)
	forge.paint(Forge.Layer.ROCK, Color(0.80, 0.72, 0.62)).ambient(0.5, 0.95)
	for spot: Vector4 in [Vector4(0.0, 0.0, 2.1, 1.25), Vector4(1.5, 1.3, 1.1, 0.95), Vector4(-1.6, -1.0, 1.3, 1.0)]:
		forge.lathe(Vector3(spot.x, 0.2, spot.y), PackedVector2Array([
			Vector2(spot.z, 0.0), Vector2(spot.z * 0.86, spot.w * 0.6), Vector2(spot.z * 0.5, spot.w), Vector2(0.0, spot.w * 1.08)]), 7)
	# Luz sumergida: discos turquesa apenas arriba del agua.
	forge.paint(Forge.Layer.SMOOTH, Color(0.45, 0.95, 0.90), Forge.Mode.LAMP, 0, 26).ambient(1.0)
	for i in 8:
		var at := Vector3(5.2, WATER + 0.02, 0.0).rotated(Vector3.UP, (i + 0.25) * PI * 0.25)
		forge.box(at, Vector3(0.42, 0.02, 0.42), "bnswe")


## Corona plana de quads: `lathe` estiraría la textura en un piso horizontal.
static func ring(forge: Forge, outer: float, inner: float, y: float) -> void:
	for i in 32:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 32.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 32.0)
		var up := Vector3(0.0, y, 0.0)
		if inner <= 0.0:
			forge.tri(a * outer + up, b * outer + up, up)
		else:
			forge.quad(a * outer + up, b * outer + up, b * inner + up, a * inner + up)


## Chorros curvos hacia el centro, delgados y encendidos por la luz sumergida.
static func _jets(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.70, 0.88, 0.95), Forge.Mode.LAMP, 0, 9).ambient(1.0)
	for i in 8:
		var turn := Basis(Vector3.UP, (i + 0.5) * PI * 0.25)
		var last := Vector3(6.6, WATER, 0.0)
		for k in range(1, 7):
			var t := k / 6.0
			var next := Vector3(6.6 - 2.6 * t, WATER + 6.4 * t * (1.0 - t), 0.0)
			forge.beam(turn * last, turn * next, 0.02 + 0.006 * k, 0.02 + 0.006 * k, turn * Vector3.BACK, 1.25)
			last = next


## Altura y vuelo de la lona: silla de montar de ocho puntas con orillas en arco.
static func _sail(angle: float, t: float) -> Vector3:
	var edge := SAIL - 2.1 * absf(sin(angle * 4.0))
	var y := 5.9 - cos(angle * 4.0) * 1.9 * t * t
	return Vector3(cos(angle) * edge * t, y, -sin(angle) * edge * t)


static func _membrane(forge: Forge, around: int, rings: int) -> void:
	for under in 2:
		# NEON bajo por dentro: la lona es translúcida y de día brilla a contraluz.
		forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.93, 0.88), Forge.Mode.NEON if under == 1 else Forge.Mode.PBR, 0, 9)
		forge.ambient(1.0 if under == 0 else 0.8)
		for i in around:
			var a := i * TAU / around
			var b := (i + 1) * TAU / around
			for k in rings:
				var near := float(k) / rings
				var far := float(k + 1) / rings
				if k == 0:
					var tip := _sail(a, 0.0)
					forge.tri(_sail(a if under == 0 else b, far), _sail(b if under == 0 else a, far), tip)
				elif under == 0:
					forge.quad(_sail(a, far), _sail(b, far), _sail(b, near), _sail(a, near))
				else:
					forge.quad(_sail(b, far), _sail(a, far), _sail(a, near), _sail(b, near))


static func masts() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in 4:
		out.append(Vector2(SAIL + 0.7, 0.0).rotated((i + 0.5) * PI * 0.5))
	return out


static func _rigging(forge: Forge) -> void:
	for spot in masts():
		var foot := Vector3(spot.x, FLOOR, spot.y)
		var out := Vector3(spot.x, 0.0, spot.y).normalized()
		var head := out * (SAIL + 0.35) + Vector3(0.0, 8.3, 0.0)
		forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 60, 90).ambient(0.6, 1.0)
		forge.beam(foot, head, 0.26, 0.26, out, 0.6)
		forge.paint(Forge.Layer.CONCRETE, Color(0.8, 0.77, 0.72)).ambient(0.45, 0.9)
		forge.box(foot + Vector3(0.0, 0.12, 0.0), Vector3(0.8, 0.24, 0.8), "b")
		forge.paint(Forge.Layer.SMOOTH, STEEL.darkened(0.3), Forge.Mode.METAL, 200, 90).ambient(1.0)
		forge.beam(head, out * (SAIL - 0.05) + Vector3(0.0, 7.8, 0.0), 0.05, 0.05)
		forge.beam(head, out * 14.6 + Vector3(0.0, FLOOR, 0.0), 0.04, 0.04)
	for i in 4:
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * PI * 0.5)
		forge.beam(out * SAIL + Vector3(0.0, 4.0, 0.0), out * 13.0 + Vector3(0.0, FLOOR, 0.0), 0.05, 0.05)


## Silueta media: brocal, espejo de agua, lagartos de cuatro lados y la lona.
static func far(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.86, 0.80, 0.72)).ambient(0.6, 1.0)
	var sides := 12 if lod == 1 else 6
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(POOL + 0.5, FLOOR), Vector2(POOL + 0.5, 0.64)]), sides)
	forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.24, 0.25), Forge.Mode.METAL, 40, 14)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(POOL + 0.5, 0.64), Vector2(0.0, 0.6)]), sides)
	_membrane(forge, 8, 1)
	if lod == 1:
		lizards(forge, 4)
		forge.paint(Forge.Layer.SMOOTH, STEEL)
		for spot in masts():
			forge.box(Vector3(spot.x, 4.2, spot.y), Vector3(0.3, 8.2, 0.3), "bt")
