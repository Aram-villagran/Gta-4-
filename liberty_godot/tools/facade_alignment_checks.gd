extends RefCounted
## Comprobaciones de alineación con las plantas variables de los solares:
## letreros de neón sobre su cara real, peatones en la acera libre, locales,
## marquesinas y club apoyados en su fachada. Lo usa slice11_variety_checks.gd
## con run(check), donde check es Callable(ok: bool, label: String).

const Building := preload("res://scripts/world/building_variety_solver.gd")
const CityGrid := preload("res://scripts/world/city_grid.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const NeonSigns := preload("res://scripts/world/street_neon_signs.gd")
const Bootstrap := preload("res://scripts/world/slice7_bootstrap.gd")
const Shelters := preload("res://scripts/world/transit_shelters.gd")

## Tolerancia de contacto (m) y radio de la cápsula del peatón (pedestrian.tscn).
const EPS := 0.01
const PED_RADIUS := 0.35
## Techo del panel de neón más alto: el vertical (centro a 4,5 m, 1,7 m de alto);
## los horizontales llegan a 4,95 + 0,82 / 2 = 5,36 m, por debajo.
const SIGN_TOP := maxf(4.5 + 1.7 * 0.5, 4.95 + 0.82 * 0.5)
## Medidas de la losa del parabús (ancho, fondo).
const PAD := Vector2(4.5, 2.2)


static func run(check: Callable) -> void:
	for col in CityGrid.COLS:
		for row in CityGrid.ROWS:
			for index in NeonSigns.FACE_NORMALS.size():
				_check_sign(check, col, row, index)
			_check_ped_line(check, col, row)
	_check_storefronts(check)
	_check_shelters(check)
	_check_club(check)


## El paño cae en la cota de la cara de su solar, cabe a lo ancho del muro y
## el edificio es más alto que el letrero.
static func _check_sign(check: Callable, col: int, row: int, index: int) -> void:
	var tag: String = "neón %d de (%d,%d)" % [index, col, row]
	var lot: int = FacadeAnchors.LOT_LOW if index < 2 else FacadeAnchors.LOT_HIGH
	var on_x: bool = index % 2 == 0
	var local: Vector2 = NeonSigns.facade_center(col, row, index)
	var face: float = FacadeAnchors.face(col, row, lot, on_x)
	check.call(is_equal_approx(local.x if on_x else local.y, face),
		tag + ": sobre la cara real del solar")
	var offset: Vector3 = Building.LOT_OFFSETS[lot]
	var size: Vector2 = Building.footprint(col, row, lot)
	var along: float = absf(local.y - offset.z) if on_x else absf(local.x - offset.x)
	var half_wall: float = size.y * 0.5 if on_x else size.x * 0.5
	var half_sign: float = float(NeonSigns.KINDS[index]["w"]) * 0.5
	check.call(along + half_sign <= half_wall + EPS, tag + ": cabe en su muro")
	check.call(Building.height(col, row, lot) >= SIGN_TOP, tag + ": el edificio supera al letrero")


## La línea de aparición queda entre la cara máxima del solar y el bordillo,
## con el radio del peatón libre a ambos lados.
static func _check_ped_line(check: Callable, col: int, row: int) -> void:
	var tag: String = "acera de (%d,%d)" % [col, row]
	var reach := 0.0
	for lot in 2:
		reach = maxf(reach, absf(FacadeAnchors.face(col, row, lot, true)))
		reach = maxf(reach, absf(FacadeAnchors.face(col, row, lot, false)))
	var line: float = FacadeAnchors.SIDEWALK_LINE
	check.call(line - PED_RADIUS > reach, tag + ": peatón fuera de los solares")
	check.call(line + PED_RADIUS < FacadeAnchors.CURB, tag + ": peatón dentro del bordillo")
	check.call(line > ChunkBuilder.LAMP_INSET, tag + ": línea más allá de las farolas")


## Cada local de fachada toca su cara (contacto exacto) sin pasar del bordillo.
static func _check_storefronts(check: Callable) -> void:
	for spec in Bootstrap.MODULES:
		var module_name: String = spec[0]
		if not Bootstrap.FACADE_FIT.has(module_name):
			continue
		var fit: Vector2 = Bootstrap.FACADE_FIT[module_name]
		var anchor: Vector3 = Bootstrap.anchor_for(module_name, spec[2])
		check.call(_touches(anchor, spec[2], fit.x, fit.y), module_name + ": apoyado en su fachada")


## Las paradas con edificio detrás tocan la fachada; ninguna pisa un solar.
static func _check_shelters(check: Callable) -> void:
	var anchors: Array[Vector3] = Shelters.anchors()
	for index in anchors.size():
		var tag: String = "parabús %d" % (index + 1)
		var anchor: Vector3 = anchors[index]
		var turned: bool = absf(sin(Shelters.YAWS[index])) > 0.5
		var size := Vector2(PAD.y, PAD.x) if turned else PAD
		check.call(not _hits_lots(anchor, size), tag + ": no pisa ningún solar")
		if Shelters.FACE_SNAP[index]:
			check.call(_touches(anchor, Shelters.ANCHORS[index], PAD.y * 0.5, PAD.y * 0.5),
				tag + ": losa contra la fachada")


## El muro del club apoya en la cara -Z del solar 0 y su entrada, en el muro.
static func _check_club(check: Callable) -> void:
	var center: Vector3 = CityGrid.block_center(FacadeAnchors.CLUB_COL, FacadeAnchors.CLUB_ROW)
	var face: float = FacadeAnchors.face(FacadeAnchors.CLUB_COL, FacadeAnchors.CLUB_ROW,
		FacadeAnchors.LOT_LOW, false)
	var back: float = FacadeAnchors.club_front_z() + FacadeAnchors.CLUB_WALL.z
	check.call(absf(back - (center.z + face)) < EPS, "club: muro contra la fachada del solar")
	var entrance: Vector3 = FacadeAnchors.club_entrance()
	check.call(absf(entrance.z - FacadeAnchors.club_front_z()) <= absf(FacadeAnchors.CLUB_ENTRANCE_OUT) + EPS
		and absf(entrance.x - center.x) < EPS, "club: entrada en el frente del muro")
	check.call(Bootstrap.anchor_for(Bootstrap.CLUB_MODULE, Vector3.ZERO).is_equal_approx(entrance),
		"club: ClubTacon anclado a la entrada")


## anchor está a `contact` de la cara de su solar, hacia la calle, y lo que
## sobresale (`reach`) no pasa del bordillo. La cara la elige el ancla original
## (`source`), igual que FacadeAnchors.snap: tras el ajuste puede quedar más
## cerca de la otra calle sin dejar de mirar a la suya.
static func _touches(anchor: Vector3, source: Vector3, contact: float, reach: float) -> bool:
	var cell: Vector2i = FacadeAnchors.cell_of(source)
	var local: Vector3 = anchor - CityGrid.block_center(cell.x, cell.y)
	var origin: Vector3 = source - CityGrid.block_center(cell.x, cell.y)
	var on_x: bool = absf(origin.x) > absf(origin.z)
	var normal: float = local.x if on_x else local.z
	var along_kept: bool = is_equal_approx(local.z if on_x else local.x,
		origin.z if on_x else origin.x)
	var lot: int = FacadeAnchors.LOT_HIGH if normal > 0.0 else FacadeAnchors.LOT_LOW
	var face: float = FacadeAnchors.face(cell.x, cell.y, lot, on_x)
	return along_kept and absf(absf(normal) - absf(face) - contact) < EPS \
		and absf(normal) + reach <= FacadeAnchors.CURB + EPS


## La planta (x, z) centrada en anchor no se mete en ningún solar de su manzana.
static func _hits_lots(anchor: Vector3, size: Vector2) -> bool:
	var cell: Vector2i = FacadeAnchors.cell_of(anchor)
	var local: Vector3 = anchor - CityGrid.block_center(cell.x, cell.y)
	var pad := Rect2(local.x - size.x * 0.5 + EPS, local.z - size.y * 0.5 + EPS,
		size.x - EPS * 2.0, size.y - EPS * 2.0)
	for lot in 2:
		var lot_size: Vector2 = Building.footprint(cell.x, cell.y, lot)
		var offset: Vector3 = Building.LOT_OFFSETS[lot]
		if pad.intersects(Rect2(offset.x - lot_size.x * 0.5, offset.z - lot_size.y * 0.5,
				lot_size.x, lot_size.y)):
			return true
	return false
