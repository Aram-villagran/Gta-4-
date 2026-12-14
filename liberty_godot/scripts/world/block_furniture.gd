extends RefCounted
## Mobiliario de acera de las manzanas del streaming (Slice 11): bancos, pilas
## de cajas e hidrante según PropDensitySolver. Todo cae en franjas libres de la
## acera, fuera de los solares de BuildingVarietySolver y lejos de las farolas
## (LAMP_INSET). Solo son cajas: la malla va a los lotes compartidos por
## material y la colisión son formas del cuerpo Solid de la manzana, así que no
## se crea ningún cuerpo nuevo y nada existe fuera del radio de detalle.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Props := preload("res://scripts/world/prop_density_solver.gd")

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

static var _bench_mat: StandardMaterial3D
static var _crate_mat: StandardMaterial3D
static var _hydrant_mat: StandardMaterial3D


## Piezas de la manzana: tamaño, centro en mundo, material y si colisiona.
## Se llama al levantar o reconstruir un chunk, nunca por frame.
static func pieces(col: int, row: int) -> Array[Dictionary]:
	var center := CityConfig.block_center(col, row)
	var out: Array[Dictionary] = []
	for i in Props.bench_count(col, row):
		var seat := _on_sidewalk(center, Vector3(BENCH_X[i], 0.0, BENCH_Z), SEAT_SIZE)
		out.append(_piece(SEAT_SIZE, seat, bench_material(), true))
		var back := seat + Vector3(0.0, (SEAT_SIZE.y + BACK_SIZE.y) * 0.5,
			(SEAT_SIZE.z - BACK_SIZE.z) * 0.5)
		out.append(_piece(BACK_SIZE, back, bench_material(), false))
	for i in Props.crate_cluster_count(col, row):
		var local := Vector3(CRATE_X0 + CRATE_PITCH * float(i), 0.0, CRATE_Z)
		var base := _on_sidewalk(center, local, CRATE_BASE)
		out.append(_piece(CRATE_BASE, base, crate_material(), true))
		var top := base + Vector3(0.0, (CRATE_BASE.y + CRATE_TOP.y) * 0.5, 0.0)
		out.append(_piece(CRATE_TOP, top, crate_material(), false))
	var spot := hydrant_local(Props.hydrant_side(col, row))
	out.append(_piece(HYDRANT_SIZE, _on_sidewalk(center, spot, HYDRANT_SIZE),
		hydrant_material(), true))
	return out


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


static func _flat(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
