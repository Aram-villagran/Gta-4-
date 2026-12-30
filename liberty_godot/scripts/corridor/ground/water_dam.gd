extends RefCounted
## Cortina de concreto de El Rejón en el lado norte del vaso: corona transitable con
## barandal, vertedor de compuertas al centro y torre de toma con pasarela.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")

const WEST := -702.0
const EAST := -484.0
## Distancia del borde norte del vaso al pie mojado de la cortina.
const TOE := 10.0
const CREST := 1.05
const DRY := 4644.6
const WET := 4650.2
const FOOT_DRY := 4641.4
const BED := -6.4
const BLOCK := 14.0
## Vertedor: tramo de la corona que se abre entre pilas.
const SPILL_FROM := -634.0
const SPILL_BAYS := 5
const BAY := 7.2
const SILL := 0.1
const TOWER := Vector2(-566.0, 4664.0)
const CONCRETE := Color(0.88, 0.86, 0.82)
const STAINED := Color(0.56, 0.54, 0.50)
## Borde de celda que cruza la cortina: de lejos cada lado se dibuja como un solo bloque.
const CELL_EDGE := -500.0
const STEEL := Color(0.24, 0.36, 0.42)
const RAIL := Color(0.82, 0.62, 0.20)


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	if not Rect2(WEST, FOOT_DRY, EAST - WEST, 30.0).intersects(area):
		return
	var spill_to := SPILL_FROM + SPILL_BAYS * BAY
	var x := WEST
	while x < EAST - 0.01:
		var next := minf(x + BLOCK if lod == 0 else EAST, EAST)
		if x < SPILL_FROM and next > SPILL_FROM:
			next = SPILL_FROM
		elif is_equal_approx(x, SPILL_FROM):
			next = spill_to
		elif lod > 0 and x < CELL_EDGE:
			next = minf(next, CELL_EDGE)
		if area.has_point(Vector2((x + next) * 0.5, DRY)):
			if is_equal_approx(x, SPILL_FROM):
				_spillway(forge, lod)
			else:
				_block(forge, x, next, lod)
		x = next
	if lod == 0 and area.has_point(Vector2(EAST - 1.0, DRY)):
		_stairs(forge)
	if area.has_point(TOWER):
		_tower(forge, lod)


## Un monolito de la cortina: sus juntas se ven porque cada bloque remete 4 cm.
static func _block(forge: Forge, x0: float, x1: float, lod: int) -> void:
	var gap := 0.04 if lod == 0 else 0.0
	_mass(forge, x0 + gap, x1 - gap, CREST)
	if lod > 0:
		return
	for z: float in [DRY + 0.15, WET - 0.15]:
		forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.7, 1.0)
		forge.box(Vector3((x0 + x1) * 0.5, CREST + 0.11, z), Vector3(x1 - x0, 0.22, 0.3), "b")
		_railing(forge, x0, x1, CREST + 0.22, z)


## Sección trapecial maciza entre dos x: talud seco, corona y paramento mojado.
static func _mass(forge: Forge, x0: float, x1: float, top: float) -> void:
	var wet_foot := WET + (top - BED) * 0.12
	forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.6, 1.0)
	forge.quad(Vector3(x1, 0.0, FOOT_DRY), Vector3(x0, 0.0, FOOT_DRY), Vector3(x0, top, DRY), Vector3(x1, top, DRY))
	forge.ambient(1.0, 1.0)
	forge.quad(Vector3(x0, top, WET), Vector3(x1, top, WET), Vector3(x1, top, DRY), Vector3(x0, top, DRY))
	# Marca de humedad: la franja que toca el agua es más oscura.
	var line := -0.55
	var line_z := WET + (top - line) * 0.12
	forge.ambient(0.8, 1.0)
	forge.quad(Vector3(x0, line, line_z), Vector3(x1, line, line_z), Vector3(x1, top, WET), Vector3(x0, top, WET))
	forge.paint(Forge.Layer.CONCRETE, STAINED).ambient(0.4, 0.8)
	forge.quad(Vector3(x0, BED, wet_foot), Vector3(x1, BED, wet_foot), Vector3(x1, line, line_z), Vector3(x0, line, line_z))
	for side: float in [-1.0, 1.0]:
		var x := x0 if side < 0.0 else x1
		var a := Vector3(x, 0.0, FOOT_DRY if side < 0.0 else WET)
		var b := Vector3(x, 0.0, WET if side < 0.0 else FOOT_DRY)
		forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.5, 0.9)
		forge.quad(a, b, Vector3(x, top, clampf(b.z, DRY, WET)), Vector3(x, top, clampf(a.z, DRY, WET)))


static func _railing(forge: Forge, x0: float, x1: float, y: float, z: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, RAIL, Forge.Mode.METAL, 60, 120).ambient(0.7, 1.0)
	for rise: float in [0.45, 0.9]:
		forge.beam(Vector3(x0, y + rise, z), Vector3(x1, y + rise, z), 0.05, 0.05)
	var count := maxi(1, roundi((x1 - x0) / 2.4))
	for i: int in count:
		forge.box(Vector3(lerpf(x0, x1, (i + 0.5) / count), y + 0.45, z), Vector3(0.06, 0.9, 0.06), "bt")


static func _spillway(forge: Forge, lod: int) -> void:
	var to := SPILL_FROM + SPILL_BAYS * BAY
	_mass(forge, SPILL_FROM, to, SILL if lod < 2 else CREST)
	if lod == 2:
		return
	for i: int in SPILL_BAYS + 1:
		var x := SPILL_FROM + i * BAY
		forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.6, 1.0)
		var plan := PackedVector2Array([Vector2(x - 0.5, 4642.0), Vector2(x - 0.5, 4650.6), Vector2(x, 4651.6),
			Vector2(x + 0.5, 4650.6), Vector2(x + 0.5, 4642.0)])
		forge.prism(plan, -1.6, 2.5, true)
	for i: int in SPILL_BAYS:
		_gate(forge, SPILL_FROM + (i + 0.5) * BAY, lod)
	forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.55, 1.0)
	forge.box(Vector3((SPILL_FROM + to) * 0.5, 2.65, 4646.4), Vector3(to - SPILL_FROM + 1.4, 0.3, 3.4))
	if lod == 0:
		_railing(forge, SPILL_FROM, to, 2.8, 4644.9)
		_railing(forge, SPILL_FROM, to, 2.8, 4647.9)


## Compuerta plana de acero con costillas, volante y vástago.
static func _gate(forge: Forge, x: float, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 120, 140).ambient(0.55, 1.0)
	forge.box(Vector3(x, 0.55, 4649.0), Vector3(BAY - 1.0, 2.9, 0.12), "b")
	if lod > 0:
		return
	for rise: float in [0.35, 0.95, 1.55]:
		forge.box(Vector3(x, rise, 4648.86), Vector3(BAY - 1.0, 0.12, 0.18), "s")
	forge.beam(Vector3(x, 1.9, 4648.9), Vector3(x, 3.7, 4648.9), 0.08, 0.08)
	forge.box(Vector3(x, 3.2, 4648.4), Vector3(0.45, 0.8, 0.4))


## Escalera del lado de la ciudad: siete peraltes de 15 cm.
static func _stairs(forge: Forge) -> void:
	forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.6, 1.0)
	for i: int in 7:
		forge.box(Vector3(EAST + 0.2 + i * 0.4, (CREST - i * 0.15) * 0.5, (DRY + WET) * 0.5 - 0.2),
			Vector3(0.4, CREST - i * 0.15, WET - DRY - 0.8), "bw")


static func _tower(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.5, 1.0)
	var t := Vector3(TOWER.x, 0.0, TOWER.y)
	forge.lathe(t, PackedVector2Array([Vector2(2.3, BED), Vector2(2.3, 1.2), Vector2(2.9, 1.7), Vector2(2.9, 2.0)]), 12 if lod == 0 else 6)
	forge.prism(PackedVector2Array([t2(-2.9, -2.9), t2(-2.9, 2.9), t2(2.9, 2.9), t2(2.9, -2.9)]), 1.75, 2.0, true)
	forge.paint(Forge.Layer.STUCCO, Color(0.92, 0.88, 0.78)).ambient(0.6, 1.0)
	forge.box(t + Vector3(0.0, 3.4, 0.3), Vector3(3.2, 2.8, 3.0), "b")
	forge.paint(Forge.Layer.CONCRETE, STAINED).ambient(0.7, 1.0)
	forge.box(t + Vector3(0.0, 4.92, 0.3), Vector3(3.8, 0.24, 3.6))
	forge.paint(Forge.Layer.CONCRETE, CONCRETE).ambient(0.55, 1.0)
	var span := TOWER.y - 2.4 - WET
	forge.box(Vector3(TOWER.x, 1.86, WET + span * 0.5 - 0.6), Vector3(1.6, 0.26, span + 1.2))
	if lod > 0:
		return
	forge.paint(Forge.Layer.SMOOTH, STEEL, Forge.Mode.METAL, 120, 140).ambient(0.6, 1.0)
	forge.box(t + Vector3(0.0, 3.1, -1.23), Vector3(0.95, 2.15, 0.1), "s")
	for i: int in 3:
		forge.box(Vector3(TOWER.x, CREST + 0.15 + i * 0.24, WET - 1.9 + i * 0.35), Vector3(1.6, 0.3 + i * 0.02, 0.36), "b")
	forge.paint(Forge.Layer.SMOOTH, RAIL, Forge.Mode.METAL, 60, 120).ambient(0.7, 1.0)
	for side: float in [-0.75, 0.75]:
		for rise: float in [0.5, 1.0]:
			forge.beam(Vector3(TOWER.x + side, 1.99 + rise, WET - 0.9), Vector3(TOWER.x + side, 1.99 + rise, TOWER.y - 2.8), 0.05, 0.05)
		for i: int in 6:
			forge.box(Vector3(TOWER.x + side, 2.49, WET - 0.8 + i * 2.2), Vector3(0.06, 1.0, 0.06), "bt")


static func t2(x: float, z: float) -> Vector2:
	return TOWER + Vector2(x, z)


static func boxes(out: PackedFloat32Array, area: Rect2) -> void:
	var to := SPILL_FROM + SPILL_BAYS * BAY
	var parts: Array[Array] = [
		[Rect2(WEST, 4642.6, SPILL_FROM - WEST, WET + 0.3 - 4642.6), CREST, 7.0],
		[Rect2(to, 4642.6, EAST - to, WET + 0.3 - 4642.6), CREST, 7.0],
		[Rect2(SPILL_FROM - 0.5, 4642.0, to - SPILL_FROM + 1.0, 8.8), 2.8, 9.0],
		[Rect2(TOWER.x - 2.9, TOWER.y - 2.9, 5.8, 5.8), 2.0, 8.0],
		[Rect2(TOWER.x - 0.8, WET - 0.6, 1.6, TOWER.y - 2.4 - WET), 1.99, 0.3],
		[Rect2(EAST, 4644.8, 1.4, 5.0), 0.6, 0.6],
		[Rect2(EAST + 1.4, 4644.8, 1.4, 5.0), 0.3, 0.3],
		[Rect2(TOWER.x - 1.6, TOWER.y - 1.2, 3.2, 3.0), 5.0, 3.0],
	]
	for part: Array in parts:
		for r: Rect2 in Layout.clipped([part[0]] as Array[Rect2], area):
			Layout.push_box(out, r, part[1], part[2])
