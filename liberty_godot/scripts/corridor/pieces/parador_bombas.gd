extends RefCounted
## Isletas con bombas del parador, estación de aire y jardinera de la orilla.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")

const DECK := 0.15
## Isletas a lo largo de X, a cada lado del centro de la marquesina.
const AISLES: Array[float] = [-4.4, 4.4]
const PUMPS: Array[float] = [-8.0, 0.0, 8.0]
const POSTS: Array[float] = [-4.0, 4.0]
const RED := Color(0.78, 0.20, 0.09)
const CREAM := Color(0.96, 0.94, 0.88)
const HOSES: Array[Color] = [Color(0.10, 0.45, 0.22), Color(0.72, 0.12, 0.10)]


static func build(forge: Forge, canopy: Vector3, lod: int) -> void:
	var home := forge.xf
	for z: float in AISLES:
		# Un cuarto de vuelta: la isleta del kit corre a lo largo de Z.
		forge.xf = home * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(canopy.x, 0.0, canopy.z + z))
		Kit.island(forge, Vector3.ZERO, Vector2(0.95, 11.2), lod)
		for post: float in POSTS:
			_post(forge, Vector3(0.0, DECK, post), canopy.y - DECK, lod)
		for pump: float in PUMPS:
			if lod == 0:
				_pump(forge, Vector3(0.0, DECK, pump))
			else:
				forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.6, 1.0)
				forge.box(Vector3(0.0, 1.2, pump), Vector3(0.6, 2.1, 1.0))
		if lod == 0:
			for end: float in [-1.0, 1.0]:
				Kit.bollard(forge, Vector3(0.45, DECK, end * 10.5))
				Kit.bollard(forge, Vector3(-0.45, DECK, end * 10.5))
				_extinguisher(forge, Vector3(0.0, DECK, end * 5.4))
	forge.xf = home


static func _post(forge: Forge, at: Vector3, high: float, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.6, 1.0)
	if lod > 0:
		forge.box(at + Vector3(0.0, high * 0.5, 0.0), Vector3(0.45, high, 0.45), "bt")
		return
	forge.prism(Kit.round_rect(Vector2(at.x, at.z), Vector2(0.24, 0.24), 0.08, 3), at.y + 0.9, at.y + high, false)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT).ambient(0.5, 1.0)
	forge.prism(Kit.round_rect(Vector2(at.x, at.z), Vector2(0.29, 0.29), 0.1, 3), at.y, at.y + 0.95, true)


## Bomba de dos caras: gabinete, carátula con pantalla, teclado y cuatro mangueras.
static func _pump(forge: Forge, at: Vector3) -> void:
	var plan := Vector2(at.x, at.z)
	forge.paint(Forge.Layer.SMOOTH, Color(0.16, 0.16, 0.17)).ambient(0.4, 0.8)
	forge.prism(Kit.round_rect(plan, Vector2(0.27, 0.52), 0.05, 2), at.y, at.y + 0.14, true)
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.prism(Kit.round_rect(plan, Vector2(0.24, 0.48), 0.06, 3), at.y + 0.14, at.y + 1.25, true)
	forge.prism(Kit.round_rect(plan, Vector2(0.14, 0.44), 0.05, 2), at.y + 1.25, at.y + 1.5, false)
	forge.prism(Kit.round_rect(plan, Vector2(0.29, 0.56), 0.1, 4), at.y + 1.5, at.y + 2.1, true)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT).ambient(0.9, 1.0)
	forge.prism(Kit.round_rect(plan, Vector2(0.31, 0.58), 0.11, 4), at.y + 2.02, at.y + 2.16, true)
	var home := forge.xf
	for side: float in [-1.0, 1.0]:
		forge.xf = home * Transform3D(Basis(Vector3.UP, side * PI * 0.5), at + Vector3(side * 0.24, 0.0, 0.0))
		_pump_face(forge)
	forge.xf = home


static func _pump_face(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.07, 0.08), Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.box(Vector3(0.0, 1.78, 0.055), Vector3(0.84, 0.4, 0.02), "n")
	forge.box(Vector3(0.0, 1.02, 0.01), Vector3(0.3, 0.3, 0.03), "n")
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.80, 0.42), Forge.Mode.NEON, 0, 26)
	Kit.text(forge, "612.40", Vector3(0.0, 1.82, 0.07), 0.12, 0.02)
	Kit.text(forge, "25.58 L", Vector3(0.0, 1.63, 0.07), 0.1, 0.017)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT)
	forge.box(Vector3(0.0, 0.42, 0.006), Vector3(0.86, 0.12, 0.012), "n")
	for i: int in 2:
		var x := -0.31 + i * 0.62
		var tint := HOSES[i]
		forge.paint(Forge.Layer.SMOOTH, tint, Forge.Mode.PAINT).ambient(0.7, 1.0)
		forge.box(Vector3(x, 1.0, 0.025), Vector3(0.2, 0.42, 0.05), "n")
		forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.05, 0.055)).ambient(0.7, 1.0)
		forge.beam(Vector3(x, 0.9, 0.1), Vector3(x, 1.14, 0.08), 0.05, 0.07)
		forge.beam(Vector3(x, 1.12, 0.08), Vector3(x, 1.16, 0.2), 0.035, 0.035)
		# La manguera cuelga del cabezal, hace la U y vuelve a la pistola.
		var hang: Array[Vector3] = [Vector3(x * 1.45, 1.55, 0.06), Vector3(x * 1.55, 0.9, 0.14), Vector3(x * 1.5, 0.38, 0.17),
			Vector3(x * 1.25, 0.24, 0.17), Vector3(x * 1.02, 0.4, 0.16), Vector3(x, 0.9, 0.11)]
		for k: int in hang.size() - 1:
			Kit.tube(forge, hang[k], hang[k + 1], 0.016, 5)


static func _extinguisher(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.75, 0.05, 0.04), Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.lathe(at, PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.09, 0.48), Vector2(0.03, 0.58), Vector2(0.0, 0.62)]), 9)


## Poste de aire y agua con su manguera enrollada y el rótulo.
static func air_station(forge: Forge, at: Vector3) -> void:
	Kit.island(forge, at, Vector2(0.8, 1.9), 0)
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.prism(Kit.round_rect(Vector2(at.x, at.z), Vector2(0.3, 0.45), 0.07, 3), at.y + DECK, at.y + 1.55, true)
	for side: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.SMOOTH, Color(0.06, 0.24, 0.42), Forge.Mode.PAINT).ambient(1.0, 1.0)
		forge.box(at + Vector3(side * 0.305, 1.15, 0.0), Vector3(0.012, 0.42, 0.74), "w" if side > 0.0 else "e")
		forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
		Kit.text(forge, "AIRE", at + Vector3(side * 0.325, 1.05, 0.0), 0.2, 0.034, side * PI * 0.5)
		forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.05, 0.055)).ambient(0.7, 1.0)
		for i: int in 10:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			var hub := at + Vector3(side * 0.34, 0.68, 0.0)
			Kit.tube(forge, hub + Vector3(0.0, cos(a), sin(a)) * 0.18, hub + Vector3(0.0, cos(b), sin(b)) * 0.18, 0.022, 5)
	Kit.bollard(forge, at + Vector3(0.0, DECK, 1.4))
	Kit.bollard(forge, at + Vector3(0.0, DECK, -1.4))


## Jardinera larga entre la gasolinera y la carretera, con nopales y magueyes.
static func planter(forge: Forge, center: Vector2, half: Vector2) -> void:
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.5, 1.0)
	forge.prism(Kit.round_rect(center, half, 1.2, 5), 0.0, 0.18, false)
	forge.paint(Forge.Layer.DIRT, Color(0.86, 0.78, 0.68)).ambient(0.8, 0.8)
	forge.polygon(Kit.round_rect(center, half, 1.2, 5), 0.18)
	var count := 13
	for i: int in count:
		var x := lerpf(center.x - half.x + 2.0, center.x + half.x - 2.0, float(i) / (count - 1))
		if absf(x + 40.0) < 3.0:
			continue
		var turn := fposmod(sin(i * 12.99) * 437.58, 1.0)
		_agave(forge, Vector3(x, 0.18, center.y + (turn - 0.5) * 1.2), 0.55 + turn * 0.45, turn * TAU)


static func _agave(forge: Forge, at: Vector3, high: float, turn: float) -> void:
	var tint := Color(0.36, 0.46, 0.38)
	for ring: Vector2 in [Vector2(0.95, 0.55), Vector2(0.55, 1.0)]:
		for i: int in 7:
			var angle := turn + TAU * (i + ring.x) / 7.0
			var out := Vector3(cos(angle), 0.0, sin(angle))
			var side := Vector3(-out.z, 0.0, out.x) * high * 0.11
			var belly := at + out * high * ring.x * 0.45 + Vector3(0.0, high * ring.y * 0.5, 0.0)
			var tip := at + out * high * ring.x + Vector3(0.0, high * ring.y, 0.0)
			forge.paint(Forge.Layer.SMOOTH, tint, Forge.Mode.PAINT).ambient(0.5, 1.0)
			forge.quad(at - side * 0.6, at + side * 0.6, belly + side, belly - side)
			forge.quad(at + side * 0.6, at - side * 0.6, belly - side, belly + side)
			forge.tri(belly - side, belly + side, tip)
			forge.tri(belly + side, belly - side, tip)


static func build_boxes(canopy: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for z: float in AISLES:
		out.append_array([canopy.x, DECK * 0.5, canopy.z + z, 21.8, DECK, 1.9, 0.0])
		for pump: float in PUMPS:
			out.append_array([canopy.x + pump, 1.2, canopy.z + z, 1.1, 2.1, 0.6, 0.0])
		for post: float in POSTS:
			out.append_array([canopy.x + post, canopy.y * 0.5, canopy.z + z, 0.55, canopy.y, 0.55, 0.0])
	out.append_array([27.0, 0.8, 26.0, 0.6, 1.6, 0.9, 0.0])
	return out
