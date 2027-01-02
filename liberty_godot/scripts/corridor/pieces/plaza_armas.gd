extends RefCounted
## Plaza de Armas de Chihuahua: manzana de 79 x 133 m enlosada en cantera, con quiosco al
## centro, andadores en diagonal y en cruz, jardineras de pasto seco, fuente al norte
## (hacia la Catedral) y estatua al sur. Origen en el centro del lote, sobre el eje del templo.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Kiosk := preload("res://scripts/corridor/pieces/plaza_quiosco.gd")
const Figures := preload("res://scripts/corridor/pieces/plaza_figuras.gd")

const PLOT := Rect2(-37.5, -66.5, 79.0, 133.0)
## Rectángulo ajardinado: alrededor queda libre el andador perimetral de 7 m.
const GARDEN := Rect2(-30.5, -59.5, 61.0, 119.0)
const FLOOR := 0.17
const CURB := 0.36
const SOIL := 0.35
const GRASS := Color(1.0, 0.94, 0.56)
const ROUND := 18.0
const FOUNTAIN := Vector3(0, 0, -38)
const STATUE := Vector3(0, 0, 38)
const CLEARING := 8.5
## Palmas y magueyes del cuadrante +X +Z, que se repiten en espejo en los otros tres.
const PALMS: Array[Vector2] = [Vector2(9, 26), Vector2(12, 38), Vector2(8, 53), Vector2(17, 53), Vector2(17, 20), Vector2(24, 12), Vector2(26, 27), Vector2(27.5, 41)]
const AGAVES: Array[Vector2] = [Vector2(6.5, 23), Vector2(20, 9), Vector2(28, 33), Vector2(5.5, 57), Vector2(22, 56), Vector2(28.5, 6)]
## Donde aparece el jugador: desde ahí se debe ver la Catedral sin nada enfrente.
const LOOKOUT := Vector2(-34, 15)
const TEMPLE_Z := -104.0
const TEMPLE_HALF := 21.0


static func build(forge: Forge, lod: int) -> void:
	_paving(forge, lod)
	if lod >= 2:
		Kiosk.far(forge, false)
		return
	_beds(forge, lod == 0)
	if lod == 1:
		Kiosk.far(forge, true)
		_far_marks(forge)
		return
	Kiosk.build(forge)
	for spot in _mirrored(AGAVES):
		Kit.agave(forge, Vector3(spot.x, SOIL, spot.y), 1.0 + fposmod(spot.x * 0.37, 0.5), spot.y)
	forge.at(FOUNTAIN)
	Figures.fountain(forge)
	forge.at(STATUE, PI)
	Figures.statue(forge)
	for spot in _ring_benches():
		forge.at(Vector3(spot.x, FLOOR, spot.y), spot.z)
		Figures.bench(forge)
	forge.at(Vector3.ZERO)


## Cuatro bancas fijas en la rotonda, pegadas a las jardineras anchas: x, z, giro.
static func _ring_benches() -> Array[Vector3]:
	return _around(16.8, 0.58)


## Un punto por cuadrante a `turn` radianes del eje X, mirando al centro: x, z, giro.
static func _around(radius: float, turn: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for angle: float in [turn, PI - turn, PI + turn, -turn]:
		out.append(Vector3(cos(angle) * radius, -sin(angle) * radius, angle - PI * 0.5))
	return out


static func _mirrored(spots: Array[Vector2]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in spots:
		out.append_array(PackedVector2Array([p, Vector2(-p.x, p.y), Vector2(p.x, -p.y), -p]))
	return out


static func _slab(forge: Forge, area: Rect2, y: float) -> void:
	var a := area.position
	var b := area.end
	forge.quad(Vector3(a.x, y, b.y), Vector3(b.x, y, b.y), Vector3(b.x, y, a.y), Vector3(a.x, y, a.y))


static func _paving(forge: Forge, lod: int) -> void:
	forge.ambient(0.95, 0.95)
	forge.paint(Kit.L.SIDEWALK, Color(0.96, 0.80, 0.72))
	_slab(forge, PLOT, FLOOR)
	if lod >= 2:
		forge.paint(Kit.L.DIRT, GRASS)
		_slab(forge, GARDEN, FLOOR + 0.005)
	forge.paint(Kit.L.ASHLAR, Color(0.98, 0.84, 0.77))
	for sign: float in [-1.0, 1.0]:
		var p := _diagonal(sign)
		forge.quad(_lift(p[0]), _lift(p[1]), _lift(p[2]), _lift(p[3]))
	if lod > 0:
		return
	forge.paint(Kit.L.ASHLAR, Color(0.80, 0.60, 0.54))
	for i in 15:
		var z := -63.0 + i * 9.0
		_slab(forge, Rect2(PLOT.position.x, z - 0.15, 6.4, 0.3), FLOOR + 0.01)
		_slab(forge, Rect2(31.1, z - 0.15, 10.4, 0.3), FLOOR + 0.01)
	for i in 7:
		var x := -27.0 + i * 9.0
		_slab(forge, Rect2(x - 0.15, PLOT.position.y, 0.3, 6.4), FLOOR + 0.01)
		_slab(forge, Rect2(x - 0.15, 60.1, 0.3, 6.4), FLOOR + 0.01)
	for ring: Vector2 in [Vector2(17.7, 17.2), Vector2(12.0, 11.5), Vector2(8.4, 7.9)]:
		Kit.arc_sweep(forge, PackedVector2Array([Vector2(ring.x, FLOOR + 0.02), Vector2(ring.y, FLOOR + 0.02)]), 32)
	forge.paint(Kit.L.SIDEWALK, Color(1.0, 0.88, 0.80))
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(17.2, FLOOR + 0.02), Vector2(12.0, FLOOR + 0.02)]), 32)
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(11.5, FLOOR + 0.02), Vector2(8.4, FLOOR + 0.02)]), 32)
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(7.9, FLOOR + 0.02), Vector2(4.6, FLOOR + 0.02)]), 32)


static func _lift(p: Vector2) -> Vector3:
	return Vector3(p.x, FLOOR + 0.01, p.y)


## Franja del andador diagonal de esquina a esquina, antihoraria vista desde arriba.
static func _diagonal(sign: float) -> PackedVector2Array:
	var way := Vector2(GARDEN.end.x * sign, GARDEN.end.y)
	var side := way.normalized().orthogonal() * 2.5
	return PackedVector2Array([way + side, way - side, -way - side, -way + side]) if side.x < 0.0 else PackedVector2Array([way - side, way + side, -way + side, -way - side])


## Jardineras: el rectángulo menos los andadores, la rotonda y los claros de fuente y estatua.
static func beds(fine: bool) -> Array[PackedVector2Array]:
	var cuts: Array[PackedVector2Array] = [_box(Rect2(-3.5, -70, 7, 140)), _box(Rect2(-50, -3.5, 100, 7)), _diagonal(1.0), _diagonal(-1.0)]
	cuts.append(_circle(Vector2.ZERO, ROUND, 32 if fine else 10))
	cuts.append(_circle(Vector2(0, FOUNTAIN.z), CLEARING, 24 if fine else 6))
	cuts.append(_circle(Vector2(0, STATUE.z), CLEARING, 24 if fine else 6))
	for corner in _box(GARDEN):
		cuts.append(_circle(corner, 8.0, 20 if fine else 4))
	var parts: Array[PackedVector2Array] = [_box(GARDEN)]
	for cut in cuts:
		var left: Array[PackedVector2Array] = []
		for part in parts:
			left.append_array(Geometry2D.clip_polygons(part, cut))
		parts = left
	for part in parts:
		if _turns_down(part):
			part.reverse()
	return parts


static func _box(area: Rect2) -> PackedVector2Array:
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])


static func _circle(center: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(center + Vector2.from_angle(TAU * (i + 0.5) / sides) * radius)
	return out


static func _turns_down(plan: PackedVector2Array) -> bool:
	var area := 0.0
	for i in plan.size():
		area += plan[i].cross(plan[(i + 1) % plan.size()])
	return area > 0.0


## Contorno metido `depth` metros con inglete, vértice a vértice.
static func _inset(plan: PackedVector2Array, depth: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in plan.size():
		var before := (plan[i] - plan[i - 1]).normalized().orthogonal()
		var after := (plan[(i + 1) % plan.size()] - plan[i]).normalized().orthogonal()
		out.append(plan[i] + (before + after) * depth / (1.0 + before.dot(after)))
	return out


static func _beds(forge: Forge, fine: bool) -> void:
	for plan in beds(fine):
		Kit.carved(forge)
		forge.ambient(0.65, 1.0)
		forge.prism(plan, FLOOR, CURB, false)
		var inner := _inset(plan, 0.3) if fine else plan
		if fine:
			for i in plan.size():
				var j := (i + 1) % plan.size()
				forge.quad(_high(plan[i]), _high(plan[j]), _high(inner[j]), _high(inner[i]))
		forge.paint(Kit.L.DIRT, GRASS)
		forge.ambient(0.9, 0.9)
		forge.polygon(inner, SOIL if fine else CURB)


static func _high(p: Vector2) -> Vector3:
	return Vector3(p.x, CURB, p.y)


static func _far_marks(forge: Forge) -> void:
	Kit.carved(forge)
	forge.at(FOUNTAIN)
	Kit.octo_sweep(forge, PackedVector2Array([Vector2(3.4, FLOOR), Vector2(3.2, 0.9)]))
	Kit.turned(forge, Vector3.ZERO, PackedVector2Array([Vector2(0.4, 0.6), Vector2(0.3, 1.5), Vector2(1.3, 2.0), Vector2(0.1, 3.6)]), 4)
	forge.at(STATUE)
	Kit.frustum(forge, Vector3(0, FLOOR, 0), Vector2(1.3, 1.3), Vector2(1.0, 1.0), 2.4, true)
	forge.paint(Kit.L.SMOOTH, Figures.BRONZE, Kit.M.METAL, 170, 95)
	Kit.turned(forge, Vector3(0, 2.5, 0), PackedVector2Array([Vector2(0.4, 0), Vector2(0.38, 1.9), Vector2(0.0, 2.7)]), 4)
	forge.at(Vector3.ZERO)


## Tramos x, z, giro para los MultiMesh de faroles, palmas y bancas sueltas.
static func anchors() -> Dictionary[StringName, PackedFloat32Array]:
	var lamps: Array[Vector3] = _around(18.8, 0.26) + _around(18.8, 0.87)
	var seats: Array[Vector3] = _around(16.8, 0.36) + _around(16.8, 0.8)
	for center: float in [FOUNTAIN.z, STATUE.z]:
		for spot in _around(9.3, 0.8):
			lamps.append(spot + Vector3(0, center, 0))
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 7.6, center, -side * PI * 0.5))
	for side: float in [-1.0, 1.0]:
		var out := side * PI * 0.5
		for z: float in [-50.0, -33.0, -16.0, 24.0, 41.0, 56.0]:
			lamps.append(Vector3(side * 31.2, z, out))
		for z: float in [-42.0, -25.0, -8.0, 32.0, 48.0]:
			seats.append(Vector3(side * 31.4, z, out))
		for x: float in [-22.0, -8.0, 8.0, 22.0]:
			lamps.append(Vector3(x, side * 60.2, (1.0 - side) * PI * 0.5))
		for x: float in [-15.0, 15.0]:
			seats.append(Vector3(x, side * 60.4, (1.0 - side) * PI * 0.5))
	var palms: Array[Vector3] = []
	for spot in _mirrored(PALMS):
		if not _blocks_temple(spot):
			palms.append(Vector3(spot.x, spot.y, spot.x * 1.7))
	return {&"farol": _flat(lamps), &"palma": _flat(palms), &"banca": _flat(seats), &"mata": _shrubs()}


## Matas bajas repartidas en las jardineras, lejos de la guarnición y sin alinearse.
static func _shrubs() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var plots: Array[PackedVector2Array] = []
	for bed in beds(false):
		plots.append_array(Geometry2D.offset_polygon(bed, -1.2))
	for i in 140:
		var spot := Vector2(fposmod(i * 0.7549, 1.0), fposmod(i * 0.5698, 1.0)) * GARDEN.size + GARDEN.position
		if plots.any(func(plot: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(spot, plot)):
			out.append_array([spot.x, spot.y, i * 2.4])
	return out


## Verdadero si el punto cae en el cono de vista entre el jugador recién llegado y el templo.
static func _blocks_temple(spot: Vector2) -> bool:
	var t := (spot.y - LOOKOUT.y) / (TEMPLE_Z - LOOKOUT.y)
	return t > 0.0 and absf(spot.x - lerpf(LOOKOUT.x, 0.0, t)) < TEMPLE_HALF * t + 1.5


static func _flat(spots: Array[Vector3]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in spots:
		out.append_array(PackedFloat32Array([p.x, p.y, p.z]))
	return out


## Mobiliario ligero extra para el lote de MultiMesh: botes, bancas de esquina y faroles.
static func furniture() -> Dictionary[StringName, PackedFloat32Array]:
	var bins := PackedFloat32Array()
	var seats := PackedFloat32Array()
	var lamps := PackedFloat32Array()
	for side: float in [-1.0, 1.0]:
		for z: float in [-40.2, -23.2, -6.2, 33.8, 49.8]:
			bins.append_array([side * 33.0, z, 0.0])
		for z: float in [-60.4, 60.4]:
			bins.append_array([side * 17.2, z, 0.0])
			seats.append_array([side * 30.0, z, PI if z > 0.0 else 0.0])
			lamps.append_array([side * 35.0, 62.5 if z > 0.0 else -62.5, 0.0])
	return {&"bote": bins, &"banca": seats, &"farol_colonial": lamps}


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var middle := PLOT.get_center()
	Kiosk.solid(out, Vector3(middle.x, FLOOR - 0.15, middle.y), Vector3(PLOT.size.x, 0.3, PLOT.size.y))
	Kiosk.solids(out)
	Kiosk.octo_solid(out, FOUNTAIN, 3.36, 0.92)
	Kiosk.solid(out, STATUE + Vector3(0, 0.23, 0), Vector3(3.1, 0.47, 3.1))
	Kiosk.solid(out, STATUE + Vector3(0, 2.4, 0), Vector3(2.2, 4.8, 2.2))
	for spot in _ring_benches():
		Kiosk.solid(out, Vector3(spot.x, FLOOR + 0.35, spot.y), Vector3(1.8, 0.7, 0.55), spot.z)
	return out

