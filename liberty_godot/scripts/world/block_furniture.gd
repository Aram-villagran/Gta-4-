extends RefCounted
## Mobiliario de acera de las manzanas del streaming (Slice 11): bancos, pilas
## de cajas e hidrante según PropDensitySolver. Todo cae en franjas libres de la
## acera, fuera de los solares de BuildingVarietySolver y lejos de las farolas
## (LAMP_INSET). Solo son cajas: la malla va a los lotes compartidos por
## material y la colisión son formas del cuerpo Solid de la manzana, así que no
## se crea ningún cuerpo nuevo y nada existe fuera del radio de detalle.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Props := preload("res://scripts/world/prop_density_solver.gd")
const Profile := preload("res://scripts/world/chunk_district_profile.gd")

## Medio lado de la acera de la manzana (36 m) y holgura hasta el bordillo.
const HALF_BLOCK := CityConfig.BLOCK_SIZE * 0.5
const CURB_GAP := 0.6
const SIDEWALK_Y := CityConfig.SIDEWALK_HEIGHT

## Franja sur, entre el solar 1 (z ≤ +14) y el bordillo: bancos hacia la calle.
const SEAT_SIZE := Vector3(1.8, 0.45, 0.6)
const BACK_SIZE := Vector3(1.8, 0.5, 0.1)
const BENCH_Z := 16.2
const BENCH_X: Array[float] = [-10.0, -4.0]

## Franja norte, entre el solar 0 (z ≥ -15) y el bordillo: pilas de cajas.
const CRATE_BASE := Vector3(1.2, 0.9, 1.0)
const CRATE_TOP := Vector3(0.8, 0.7, 0.8)
const CRATE_Z := -16.4
const CRATE_X0 := -12.0
const CRATE_PITCH := 3.0

## Hidrante pegado al bordillo, a HYDRANT_ALONG del centro del lado elegido.
## Los lados giran en sentido horario: 0 norte, 1 este, 2 sur, 3 oeste.
const HYDRANT_SIZE := Vector3(0.36, 0.8, 0.36)
const HYDRANT_INSET := HALF_BLOCK - CURB_GAP
const HYDRANT_ALONG := 8.0

## Piezas de los huecos por barrio (chunk_district_profile.gd).
const BIN_SIZE := Vector3(0.6, 0.95, 0.6)
const BOLLARD_SIZE := Vector3(0.22, 0.9, 0.22)
const PLANTER_SIZE := Vector3(1.2, 0.55, 1.0)
const PLANT_SIZE := Vector3(1.0, 0.6, 0.8)

static var _bench_mat: StandardMaterial3D
static var _crate_mat: StandardMaterial3D
static var _hydrant_mat: StandardMaterial3D
static var _metal_mat: StandardMaterial3D
static var _leaf_mat: StandardMaterial3D


## Piezas de la manzana: tamaño, centro en mundo, material y si colisiona.
## Se llama al levantar o reconstruir un chunk, nunca por frame.
static func pieces(col: int, row: int) -> Array[Dictionary]:
	var center := CityConfig.block_center(col, row)
	var out: Array[Dictionary] = []
	for i in Props.bench_count(col, row):
		_append_bench(out, center, Vector3(BENCH_X[i], 0.0, BENCH_Z))
	for i in Props.crate_cluster_count(col, row):
		_append_stack(out, center, Vector3(CRATE_X0 + CRATE_PITCH * float(i), 0.0, CRATE_Z),
			CRATE_BASE, CRATE_TOP, crate_material(), crate_material())
	for slot in Profile.slot_count(col, row):
		_append_slot(out, center, slot, Profile.slot_kind(col, row, slot))
	var spot := hydrant_local(Props.hydrant_side(col, row))
	out.append(_piece(HYDRANT_SIZE, _on_sidewalk(center, spot, HYDRANT_SIZE),
		hydrant_material(), true))
	return out


## Pieza de un hueco del perfil del barrio. STREETLIGHT deja el hueco libre.
static func _append_slot(out: Array[Dictionary], center: Vector3, slot: int, kind: int) -> void:
	var spot: Vector2 = Profile.SLOTS[slot]
	var local := Vector3(spot.x, 0.0, spot.y)
	match kind:
		Props.PropKind.BENCH:
			_append_bench(out, center, local)
		Props.PropKind.CRATE_STACK:
			_append_stack(out, center, local, CRATE_BASE, CRATE_TOP,
				crate_material(), crate_material())
		Props.PropKind.PLANTER:
			_append_stack(out, center, local, PLANTER_SIZE, PLANT_SIZE,
				metal_material(), leaf_material())
		Props.PropKind.TRASH_BIN:
			out.append(_piece(BIN_SIZE, _on_sidewalk(center, local, BIN_SIZE),
				metal_material(), true))
		Props.PropKind.BOLLARD:
			out.append(_piece(BOLLARD_SIZE, _on_sidewalk(center, local, BOLLARD_SIZE),
				metal_material(), true))


## Banco con el respaldo hacia el bordillo de su franja.
static func _append_bench(out: Array[Dictionary], center: Vector3, local: Vector3) -> void:
	var seat := _on_sidewalk(center, local, SEAT_SIZE)
	out.append(_piece(SEAT_SIZE, seat, bench_material(), true))
	var back := seat + Vector3(0.0, (SEAT_SIZE.y + BACK_SIZE.y) * 0.5,
		(SEAT_SIZE.z - BACK_SIZE.z) * 0.5 * signf(local.z))
	out.append(_piece(BACK_SIZE, back, bench_material(), false))


## Dos cajas apiladas. Solo colisiona la de abajo.
static func _append_stack(out: Array[Dictionary], center: Vector3, local: Vector3,
		base_size: Vector3, top_size: Vector3, base_mat: Material, top_mat: Material) -> void:
	var base := _on_sidewalk(center, local, base_size)
	out.append(_piece(base_size, base, base_mat, true))
	out.append(_piece(top_size,
		base + Vector3(0.0, (base_size.y + top_size.y) * 0.5, 0.0), top_mat, false))


## Posición local del hidrante: el lado norte girado `side` cuartos de vuelta.
static func hydrant_local(side: int) -> Vector3:
	var north := Vector3(HYDRANT_ALONG, 0.0, -HYDRANT_INSET)
	return north.rotated(Vector3.UP, -PI * 0.5 * float(side))


static func _on_sidewalk(center: Vector3, local: Vector3, size: Vector3) -> Vector3:
	return center + local + Vector3(0.0, SIDEWALK_Y + size.y * 0.5, 0.0)


static func _piece(size: Vector3, position3: Vector3, material: Material,
		solid: bool) -> Dictionary:
	return {"size": size, "pos": position3, "mat": material, "solid": solid}


static func bench_material() -> StandardMaterial3D:
	if _bench_mat == null:
		_bench_mat = _flat(Color(0.30, 0.20, 0.13), 0.8)
	return _bench_mat


static func crate_material() -> StandardMaterial3D:
	if _crate_mat == null:
		_crate_mat = _flat(Color(0.52, 0.40, 0.24), 0.9)
	return _crate_mat


static func hydrant_material() -> StandardMaterial3D:
	if _hydrant_mat == null:
		_hydrant_mat = _flat(Color(0.62, 0.08, 0.06), 0.45)
	return _hydrant_mat


static func metal_material() -> StandardMaterial3D:
	if _metal_mat == null:
		_metal_mat = _flat(Color(0.24, 0.26, 0.28), 0.6)
	return _metal_mat


static func leaf_material() -> StandardMaterial3D:
	if _leaf_mat == null:
		_leaf_mat = _flat(Color(0.16, 0.30, 0.13), 0.95)
	return _leaf_mat


static func _flat(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
