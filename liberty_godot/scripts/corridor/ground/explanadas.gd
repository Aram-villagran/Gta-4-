extends RefCounted
## Predios abiertos que no son pieza: el piso de la explanada de La X, a losas con bandas y
## jardineras, y el estacionamiento arbolado de El Paso. Un punto pertenece a una sola celda.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")

const LOT_X := Rect2(-407.5, -4437.5, 199.0, 287.5)
const LOT_EP := Rect2(-91.5, -5891.5, 79.0, 133.0)
const TILE := Vector2(14.2, 14.35)
const GAP := 0.3
const LIFT := Map.CURB + 0.014
## Dentro de este radio manda la pieza de La X, y su paseo en cruz queda despejado.
const ROUND := 44.0
const CLEAR := 54.0
const WALK := 12.0
const BED_TALL := 0.42
const PALE := Color(0.95, 0.90, 0.82)
const BRICK := Color(0.72, 0.52, 0.44)
const STALL := 2.7
const DEEP := 5.0
const AISLE := 7.75
const MARGIN := 4.0
const ISLAND_EVERY := 9


static func build_cell(forge: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	if area.intersects(LOT_X):
		_tiles(forge, area)
	if area.has_point(LOT_EP.get_center()):
		_parking(forge, lod)
	for bed: Rect2 in beds(area):
		_bed(forge, bed, lod)


static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for bed: Rect2 in beds(Map.cell_rect(cell)):
		Layout.push_box(out, bed, Map.CURB + BED_TALL, BED_TALL + 0.2)
	autos(func(_n: StringName, p: Vector3, _g: float) -> void: Layout.push_box(out, Rect2(p.x - 2.3, p.z - 0.9, 4.6, 1.8), 1.6, 1.6), Map.cell_rect(cell))
	return out


## Jardineras cuyo centro cae en el área.
static func beds(area: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if area.intersects(LOT_X):
		var home := _home()
		for i: int in range(1, 14, 2):
			for k: int in range(1, 20, 2):
				var p := LOT_X.position + Vector2(i, k) * TILE
				var off := (p - home).abs()
				if off.length() > CLEAR and minf(off.x, off.y) > WALK:
					out.append(Rect2(p - Vector2(2.6, 1.3), Vector2(5.2, 2.6)))
	if area.intersects(LOT_EP):
		var lot := LOT_EP.grow(-MARGIN)
		for row: int in range(1, 4):
			for k: int in range(0, 46, ISLAND_EVERY):
				out.append(Rect2(_row(row) - DEEP + 0.3, lot.position.y + k * STALL + 0.2, DEEP * 2.0 - 0.6, STALL - 0.4))
	return out.filter(func(r: Rect2) -> bool: return area.has_point(r.get_center()))


static func _home() -> Vector2:
	var at: Vector3 = Map.SITES[&"la_x"][0]
	return Vector2(at.x, at.z)


## Losas grandes en dos tonos: la junta es el concreto de la manzana que asoma entre ellas.
static func _tiles(forge: Forge, area: Rect2) -> void:
	var home := _home()
	forge.ambient(1.0, 1.0)
	for i: int in 14:
		for k: int in 20:
			var tile := Rect2(LOT_X.position + Vector2(i, k) * TILE, TILE)
			var mid := tile.get_center()
			if not area.has_point(mid) or mid.distance_to(home) < ROUND - 10.5:
				continue
			forge.paint(Forge.Layer.SIDEWALK, BRICK if (i % 4 == 0) != (k % 4 == 0) else PALE)
			_flat(forge, tile.grow(-GAP), LIFT)


static func _flat(forge: Forge, r: Rect2, y: float) -> void:
	forge.quad(Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y),
		Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))


## Eje de cada hilera doble, de poniente a oriente. La 0 y la 4 son las orillas.
static func _row(index: int) -> float:
	return LOT_EP.position.x + MARGIN + index * (DEEP * 2.0 + AISLE)


static func _parking(forge: Forge, lod: int) -> void:
	var lot := LOT_EP.grow(-MARGIN)
	forge.paint(Forge.Layer.ASPHALT, Color(0.9, 0.9, 0.9)).ambient(0.95, 0.95)
	_flat(forge, lot, LIFT)
	if lod > 0:
		return
	forge.paint(Forge.Layer.SMOOTH, Color(0.88, 0.86, 0.78), Forge.Mode.PAINT)
	for row: int in 5:
		var left := maxf(_row(row) - DEEP, lot.position.x)
		var right := minf(_row(row) + DEEP, lot.end.x)
		for k: int in 47:
			_flat(forge, Rect2(left, lot.position.y + k * STALL - 0.06, right - left, 0.12), LIFT + 0.012)


## Brocal corrido, tierra y magueyes. De lejos queda la caja con su tierra.
static func _bed(forge: Forge, r: Rect2, lod: int) -> void:
	var mid := Vector3(r.get_center().x, Map.CURB, r.get_center().y)
	var top := Vector3.UP * BED_TALL
	forge.paint(Forge.Layer.CONCRETE, Color(0.9, 0.84, 0.76)).ambient(0.6, 1.0)
	forge.box(mid + top * 0.5, Vector3(r.size.x, BED_TALL, r.size.y))
	forge.paint(Forge.Layer.DIRT, Color(0.74, 0.66, 0.5)).ambient(0.85, 0.85)
	_flat(forge, r.grow(-0.28), Map.CURB + BED_TALL + 0.015)
	if lod > 0:
		return
	for side: float in [-1.0, 1.0]:
		var pick := Layout.chance(mid.x + side, mid.z)
		Kit.agave(forge, mid + top + Vector3(side * r.size.x * 0.32, 0.0, 0.0), lerpf(0.7, 1.1, pick), pick * TAU)


## Autos del estacionamiento del centro de El Paso, uno por cajón ocupado.
static func autos(pon: Callable, area: Rect2) -> void:
	const TIPOS: Array[StringName] = [&"auto_sedan", &"auto_camioneta", &"auto_van", &"auto_sedan"]
	if not area.intersects(LOT_EP):
		return
	var lot := LOT_EP.grow(-MARGIN)
	for row: int in 4:
		for lado: float in [-1.0, 1.0]:
			var x := _row(row) + lado * DEEP * 0.5
			for k: int in floori(lot.size.y / STALL):
				var z := lot.position.y + (k + 0.5) * STALL
				var azar := Layout.chance(x, z)
				var jardin := row > 0 and k % ISLAND_EVERY == 0
				if not jardin and x > lot.position.x + 1.0 and x < lot.end.x - 1.0 and azar < 0.45:
					pon.call(TIPOS[int(azar * 100.0) % 4], Vector3(x, 0.17, z), lado * PI * 0.5)
