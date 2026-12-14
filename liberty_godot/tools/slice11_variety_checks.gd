extends SceneTree
## Comprobaciones del Slice 11: determinismo y límites de BuildingVarietySolver,
## NpcVarietySolver y PropDensitySolver, más la alineación de letreros, locales,
## marquesinas, club y peatones con las plantas variables. Uso:
##   godot --headless --path . -s res://tools/slice11_variety_checks.gd

const Building := preload("res://scripts/world/building_variety_solver.gd")
const Npc := preload("res://scripts/world/npc_variety_solver.gd")
const Props := preload("res://scripts/world/prop_density_solver.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const Furniture := preload("res://scripts/world/block_furniture.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const FacadeChecks := preload("res://tools/facade_alignment_checks.gd")

## Muestras por solver: 20 manzanas repartidas por los cuatro distritos y 20
## identificadores de peatón.
const SAMPLES := 20
const BLOCKS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, -3), Vector2i(-1, 2), Vector2i(3, 0),
	Vector2i(-4, 0), Vector2i(-6, -5), Vector2i(0, -7), Vector2i(-8, 3), Vector2i(2, -4),
	Vector2i(0, 8), Vector2i(3, 6), Vector2i(-2, 10), Vector2i(5, 7), Vector2i(-7, 9),
	Vector2i(7, 0), Vector2i(8, -3), Vector2i(11, 5), Vector2i(9, 9), Vector2i(10, -9),
]
const DISTRICTS: Array[StringName] = [&"centro", &"residencial", &"industrial", &"puerto"]
## Margen de la farola: el solar no puede pasar de LAMP_INSET menos su radio.
const LAMP_HALF := 0.08
## Límite del solar 1 en z local (lo marca la acera sur de la manzana).
const LOT1_MAX_Z := 14.0

var _checks: int = 0
var _fails: int = 0


func _initialize() -> void:
	print("== LIBERTY · Slice 11 · variedad determinista ==")
	_check_buildings()
	_check_chunk_lots()
	_check_npcs()
	_check_props()
	_check_furniture()
	FacadeChecks.run(_check)
	_check(Building.height(0, 0, 0) > Building.height(0, 8, 0),
		"el centro (0,0) es más alto que la industria (0,8)")
	print("RESULTADO SLICE11: %d comprobaciones, %d fallos." % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FALLO: %s" % label)


func _check_buildings() -> void:
	for block in BLOCKS:
		for lot in 2:
			_check_lot(block.x, block.y, lot)


func _check_lot(col: int, row: int, lot: int) -> void:
	var tag: String = "solar %d de (%d,%d)" % [lot, col, row]
	var size: Vector2 = Building.footprint(col, row, lot)
	_check(size == Building.footprint(col, row, lot), tag + ": planta determinista")
	var max_size: Vector2 = Vector2(20.0, 16.0) if lot == 0 else Vector2(14.0, 12.0)
	var min_size: Vector2 = Vector2(16.0, 13.0) if lot == 0 else Vector2(10.0, 9.0)
	_check(size.x >= min_size.x and size.x <= max_size.x, tag + ": ancho en rango")
	_check(size.y >= min_size.y and size.y <= max_size.y, tag + ": fondo en rango")
	var offset: Vector2 = Vector2(-7.0, -7.0) if lot == 0 else Vector2(9.0, 8.0)
	var reach: float = ChunkBuilder.LAMP_INSET - LAMP_HALF
	_check(absf(offset.x) + size.x * 0.5 <= reach
		and absf(offset.y) + size.y * 0.5 <= reach, tag + ": no invade la farola")
	if lot == 1:
		_check(offset.y + size.y * 0.5 <= LOT1_MAX_Z, tag + ": z local <= +14")
	var h: float = Building.height(col, row, lot)
	_check(h == Building.height(col, row, lot), tag + ": altura determinista")
	var span: Vector2 = Building.height_range(Economy.district_of(col, row))
	_check(h > 0.0 and h <= span.y * 1.18 + 0.001, tag + ": altura en rango")
	var roof: float = Building.rooftop_scale(col, row, lot)
	_check(roof >= 0.28 and roof <= 0.44, tag + ": azotea en rango")
	_check(Building.has_neon(col, row, lot, h) == Building.has_neon(col, row, lot, h),
		tag + ": neón determinista")
	_check(not Building.has_neon(col, row, lot, 6.5), tag + ": sin neón en 6,5 m")
	var slot: int = Building.facade_slot(col, row, lot)
	_check(slot >= 0 and slot <= 2, tag + ": fachada en 0..2")


## Los dos solares no se solapan y chunk_builder devuelve lo mismo que el solver.
func _check_chunk_lots() -> void:
	for block in BLOCKS:
		var lots: Array[Dictionary] = ChunkBuilder.lots(block.x, block.y)
		var a: Vector2 = Building.footprint(block.x, block.y, 0)
		var b: Vector2 = Building.footprint(block.x, block.y, 1)
		var size0: Vector3 = lots[0]["size"]
		var size1: Vector3 = lots[1]["size"]
		_check(is_equal_approx(size0.x, a.x) and is_equal_approx(size0.z, a.y)
			and is_equal_approx(size1.x, b.x) and is_equal_approx(size1.z, b.y),
			"chunk_builder usa la planta del solver en (%d,%d)" % [block.x, block.y])
		_check(is_equal_approx(size0.y, Building.height(block.x, block.y, 0)),
			"chunk_builder usa la altura del solver en (%d,%d)" % [block.x, block.y])
		var x_gap: bool = -7.0 + a.x * 0.5 <= 9.0 - b.x * 0.5
		var z_gap: bool = -7.0 + a.y * 0.5 <= 8.0 - b.y * 0.5
		_check(x_gap or z_gap, "los solares no se solapan en (%d,%d)" % [block.x, block.y])


func _check_npcs() -> void:
	for i in SAMPLES:
		var seed_id: int = i * 7919 + 13
		var district: StringName = DISTRICTS[i % DISTRICTS.size()]
		var tag: String = "peatón %d (%s)" % [seed_id, district]
		var torso: float = Npc.torso_scale_xz(seed_id, district)
		_check(torso == Npc.torso_scale_xz(seed_id, district), tag + ": torso determinista")
		_check(torso >= 0.90 and torso <= 1.18, tag + ": torso en rango")
		var legs: float = Npc.leg_scale_xz(seed_id)
		_check(legs >= 0.92 and legs <= 1.08, tag + ": piernas en rango")
		var stride: float = Npc.stride_scale(seed_id, district)
		_check(stride == Npc.stride_scale(seed_id, district), tag + ": zancada determinista")
		_check(stride >= 0.92 and stride <= 1.14, tag + ": zancada en rango")
		var slot: int = Npc.palette_slot(seed_id, district)
		_check(slot >= 0 and slot <= 3, tag + ": paleta en 0..3")
		_check(Npc.district_name(Npc.district_id(district)) == district,
			tag + ": ida y vuelta del distrito")


func _check_props() -> void:
	for block in BLOCKS:
		var col: int = block.x
		var row: int = block.y
		var tag: String = "manzana (%d,%d)" % [col, row]
		var district: int = Economy.district_of(col, row)
		var level: int = Economy.level_of(district)
		var benches: int = Props.bench_count(col, row)
		_check(benches == Props.bench_count(col, row), tag + ": bancos deterministas")
		var max_benches: int = 2 if level == Economy.HIGH else (1 if level == Economy.MID else 0)
		var min_benches: int = 1 if level == Economy.HIGH else 0
		_check(benches >= min_benches and benches <= max_benches, tag + ": bancos por nivel")
		var crates: int = Props.crate_cluster_count(col, row)
		_check(crates == Props.crate_cluster_count(col, row), tag + ": cajas deterministas")
		var working: bool = district == Economy.PUERTO or district == Economy.INDUSTRIAL
		_check((crates >= 1 and crates <= 3) if working else crates == 0,
			tag + ": cajas solo en puerto/industria")
		var side: int = Props.hydrant_side(col, row)
		_check(side == Props.hydrant_side(col, row) and side >= 0 and side <= 3,
			tag + ": hidrante en 0..3")


## Mobiliario de acera del streaming: cuántas piezas da PropDensitySolver, que
## ninguna pise un solar ni una farola y que quepa en la acera de la manzana.
func _check_furniture() -> void:
	for block in BLOCKS:
		var tag: String = "mobiliario (%d,%d)" % [block.x, block.y]
		var center: Vector3 = CityConfig.block_center(block.x, block.y)
		var pieces: Array[Dictionary] = Furniture.pieces(block.x, block.y)
		var expected: int = Props.bench_count(block.x, block.y) \
			+ Props.crate_cluster_count(block.x, block.y)
		_check(pieces.size() == expected * 2 + 1, tag + ": bancos y cajas con dos piezas, más el hidrante")
		var clear := true
		var solids := 0
		for piece in pieces:
			var rect := _rect_xz(piece["pos"] - center, piece["size"])
			clear = clear and _inside_sidewalk(rect) and not _hits_lots(rect, block)
			solids += 1 if piece["solid"] else 0
		_check(solids == expected + 1, tag + ": una forma sólida por banco, pila e hidrante")
		_check(clear, tag + ": fuera de solares y farolas, dentro de la acera")


func _rect_xz(local: Vector3, size: Vector3) -> Rect2:
	return Rect2(local.x - size.x * 0.5, local.z - size.z * 0.5, size.x, size.z)


func _inside_sidewalk(rect: Rect2) -> bool:
	var half: float = CityConfig.BLOCK_SIZE * 0.5
	var lamp_a := Rect2(-ChunkBuilder.LAMP_INSET - LAMP_HALF, -ChunkBuilder.LAMP_INSET - LAMP_HALF,
		LAMP_HALF * 2.0, LAMP_HALF * 2.0)
	var lamp_b := Rect2(ChunkBuilder.LAMP_INSET - LAMP_HALF, ChunkBuilder.LAMP_INSET - LAMP_HALF,
		LAMP_HALF * 2.0, LAMP_HALF * 2.0)
	return Rect2(-half, -half, half * 2.0, half * 2.0).encloses(rect) \
		and not rect.intersects(lamp_a) and not rect.intersects(lamp_b)


func _hits_lots(rect: Rect2, block: Vector2i) -> bool:
	for lot in 2:
		var size: Vector2 = Building.footprint(block.x, block.y, lot)
		var offset: Vector3 = Building.LOT_OFFSETS[lot]
		if rect.intersects(_rect_xz(offset, Vector3(size.x, 0.0, size.y))):
			return true
	return false
