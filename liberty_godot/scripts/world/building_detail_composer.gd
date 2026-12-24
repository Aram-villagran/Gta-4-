extends Node3D
## Comercios de banqueta de cada barrio: vitrina con cortina metálica, toldo,
## marquesina o lámina y rótulo pintado, más la azotea que pone rooftop_details.gd.
## Todo sale del hash de (col, row, hueco) y se apoya en la cara real del solar
## (BuildingVarietySolver y chunk_district_profile.gd).
##
## Las manzanas del streaming lo piden desde chunk_builder.gd: fill() suma cajas a los
## lotes de la celda y mount() cuelga de la manzana lo que no se puede fundir (la
## cortina, que se mueve, y las letras). Este nodo viste además el núcleo, que ya
## trae sus letreros de neón y sus azoteas altas.
##
## La cara +Z del solar 1 queda libre: ahí van los talleres, el empeño, los cajeros y
## los puestos. En la cara -Z los huecos dejan 8,4 m al centro para el portal o el 24/7.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const Profile := preload("res://scripts/world/chunk_district_profile.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const ChunkBatchQueue := preload("res://scripts/world/chunk_batch_queue.gd")
const RooftopDetails := preload("res://scripts/world/rooftop_details.gd")
const ShopNames := preload("res://scripts/world/shop_names.gd")
const ShopMaterials := preload("res://scripts/world/shop_materials.gd")

## Frentes de calle con dos huecos cada uno: solar, normal, distancia de cada hueco al
## eje del muro y franja de acera (m) que la cubierta deja libre hasta el bordillo.
const FRONTS := [
	[0, Vector3.FORWARD, 6.1, 2.0],
	[0, Vector3.LEFT, 3.4, 0.2],
	[1, Vector3.RIGHT, 2.5, 0.2],
]
const WEST_SLOTS: Array[int] = [2, 3]
const EAST_SLOTS: Array[int] = [4, 5]

## Medidas del comercio (m), con la altura contada desde la banqueta.
const OPENING := Vector2(3.0, 2.4)
const COVER_WIDTH := 3.7
const COVER_DEPTH := 1.3
const COVER_TOP := 2.95
const COVER_EDGE := 2.5
const SIGN_SIZE := Vector3(3.5, 0.86, 0.12)
## El rótulo va sobre la banda de neón (3,52 m). Si el muro no llega, sobre la cornisa.
const SIGN_Y := 3.96

const HASH_SHOP := 40
const HASH_PAINT := 50

## Fracción de huecos con comercio en cada barrio.
const CHANCE := {&"centro": 0.75, &"residencial": 0.45, &"industrial": 0.55, &"puerto": 0.5}

## Manzana -> sus comercios: se piden al levantar la colisión y otra vez en los lotes.
static var _bays: Dictionary = {}
static var _shutter_mesh: BoxMesh


## Cortinas de una manzana: un solo nodo colgado del dintel que baja al anochecer y
## sube al amanecer con la señal del ciclo solar. Sin _process: lo mueve un Tween.
class Shutters extends MultiMeshInstance3D:
	const ROLLED := 0.02
	const MOVE_SECONDS := 2.5
	var _tween: Tween = null

	func _ready() -> void:
		add_to_group(&"shop_shutters")
		var clock := get_node_or_null(^"/root/DayNight")
		if clock == null:
			return
		scale.y = 1.0 if clock.is_night() else ROLLED
		clock.phase_changed.connect(_move)

	func _move(night: bool) -> void:
		if _tween != null:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, ^"scale:y", 1.0 if night else ROLLED, MOVE_SECONDS)


## Núcleo 4 × 3: los mismos lotes por celda que el streaming, hechos al arrancar.
func _ready() -> void:
	ShopNames.warm_up()
	var queue := ChunkBatchQueue.new(self, "Shops", true, fill)
	for col in range(CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX + 1):
		for row in range(CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX + 1):
			queue.add(Vector2i(col, row))
			mount(self, col, row)
	queue.step(ChunkBatchQueue.NO_DEADLINE, Vector3.ZERO)


static func has_shop(col: int, row: int, slot: int) -> bool:
	if CityConfig.is_core(col, row) and FRONTS[slot >> 1][1] == Vector3.FORWARD:
		return false
	return CityConfig.chunk_value(col, row, HASH_SHOP + slot) \
		< float(CHANCE[CityConfig.neighborhood(col, row)])


## Cuadra comercial: los cuatro huecos que miran a la calle entre dos manzanas vecinas.
static func is_shopping_street(west: int, east: int, row: int) -> bool:
	for i in 2:
		if not has_shop(west, row, EAST_SLOTS[i]) or not has_shop(east, row, WEST_SLOTS[i]):
			return false
	return true


## Comercios de la manzana (lista compartida, solo de lectura). "at" está en el muro, a
## ras de banqueta y con +Z hacia la calle. "reach" es lo que vuela la cubierta sin
## acercarse al bordillo y "sign", la altura del centro del rótulo.
static func bays(col: int, row: int) -> Array[Dictionary]:
	var key := Vector2i(col, row)
	if not _bays.has(key):
		_bays[key] = _solve_bays(col, row)
	return _bays[key]


static func _solve_bays(col: int, row: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in FRONTS.size() * 2:
		if not has_shop(col, row, slot):
			continue
		var front: Array = FRONTS[slot >> 1]
		var normal: Vector3 = front[1]
		var plan := Building.footprint(col, row, front[0])
		var offset: Vector3 = Building.LOT_OFFSETS[front[0]]
		var wall := offset + normal * (absf(normal.x) * plan.x + absf(normal.z) * plan.y) * 0.5
		var facing := Basis(Vector3.UP, atan2(normal.x, normal.z))
		var along: float = front[2] * (1.0 if slot % 2 == 0 else -1.0)
		out.append({"slot": slot, "lot": front[0], "sign": _sign_height(col, row, front[0]),
			"reach": minf(COVER_DEPTH, CityConfig.BLOCK_SIZE * 0.5 - wall.dot(normal) - front[3]),
			"at": Transform3D(facing, CityConfig.block_center(col, row) + wall
				+ facing.x * along + Vector3.UP * CityConfig.SIDEWALK_HEIGHT)})
	return out


## Suma la manzana a los lotes de ChunkBatchQueue. `lots` son los solares que levanta
## chunk_builder.gd: el núcleo no los pasa y sus azoteas las viste RooftopDetails.build().
static func fill(col: int, row: int, batches: Dictionary, lots: Array[Dictionary] = []) -> void:
	var zone := CityConfig.neighborhood(col, row)
	var flat: bool = ShopMaterials.LOOKS[zone]["cover"] == &"marquesina"
	for bay in bays(col, row):
		var at: Transform3D = bay["at"]
		var look: Array = ShopMaterials.kit(zone)[_pick(col, row, HASH_PAINT + bay["slot"], 2)]
		_put(batches, ShopMaterials.showcase(), at, Vector3(0.0, OPENING.y * 0.5, 0.02),
			Vector3(OPENING.x, OPENING.y, 0.06))
		_put(batches, PbrMaterials.roof(), at, Vector3(0.0, OPENING.y + 0.1, 0.13),
			Vector3(OPENING.x + 0.3, 0.24, 0.26))
		_fill_cover(batches, at, bay["reach"], flat, look)
		if not CityConfig.is_core(col, row):
			_put(batches, look[0], at, Vector3(0.0, bay["sign"], SIGN_SIZE.z * 0.5), SIGN_SIZE)
	for i in lots.size():
		RooftopDetails.fill(col, row, i, lots[i], batches)


## Lo que no va en lotes. Se libera con `parent`, el nodo de la manzana.
static func mount(parent: Node3D, col: int, row: int) -> void:
	var shops := bays(col, row)
	if shops.is_empty():
		return
	parent.add_child(_make_shutters(shops))
	if CityConfig.is_core(col, row):
		return
	var zone := CityConfig.neighborhood(col, row)
	var first := _pick(col, row, HASH_PAINT, 1 << 16)
	for bay in shops:
		var letters := ShopNames.letters(zone, first + int(bay["slot"]))
		letters.transform = (bay["at"] as Transform3D) \
			.translated_local(Vector3(0.0, bay["sign"], SIGN_SIZE.z + 0.01))
		parent.add_child(letters)


## Centro del rótulo sobre la banqueta: en el muro, o de pie en la cornisa si es bajo.
static func _sign_height(col: int, row: int, lot: int) -> float:
	var wall := height(col, row, lot)
	if wall >= SIGN_Y + SIGN_SIZE.y * 0.5:
		return SIGN_Y
	return wall + _cornice(col, row) + SIGN_SIZE.y * 0.5


static func height(col: int, row: int, lot: int) -> float:
	return Building.height(col, row, lot) if CityConfig.is_core(col, row) \
		else Profile.height(col, row, lot)


static func _cornice(col: int, row: int) -> float:
	return Economy.cornice_height(Economy.level_of(Economy.district_of(col, row)))


static func _pick(col: int, row: int, index: int, count: int) -> int:
	return int(CityConfig.chunk_value(col, row, index) * count)


## Losa de marquesina con el canto pintado, o toldo y lámina inclinados con faldón.
static func _fill_cover(batches: Dictionary, at: Transform3D, reach: float, flat: bool,
		look: Array) -> void:
	if flat:
		_put(batches, look[1], at, Vector3(0.0, 2.86, reach * 0.5),
			Vector3(COVER_WIDTH, 0.14, reach))
		_put(batches, look[0], at, Vector3(0.0, 2.86, reach - 0.03),
			Vector3(COVER_WIDTH + 0.02, 0.24, 0.08))
		return
	var drop := COVER_TOP - COVER_EDGE
	_put(batches, look[1], at, Vector3(0.0, COVER_EDGE + drop * 0.5, reach * 0.5),
		Vector3(COVER_WIDTH, 0.04, Vector2(reach, drop).length()), atan2(drop, reach))
	_put(batches, look[1], at, Vector3(0.0, COVER_EDGE - 0.09, reach - 0.03),
		Vector3(COVER_WIDTH, 0.18, 0.04))


## Caja unitaria escalada, inclinada `tilt` rad y puesta en el marco `at`.
static func _put(batches: Dictionary, material: Material, at: Transform3D, offset: Vector3,
		size: Vector3, tilt := 0.0) -> void:
	(batches.get_or_add(material, []) as Array).append(at * Transform3D(
		Basis(Vector3.RIGHT, tilt) * Basis.from_scale(size), offset))


static func _make_shutters(shops: Array[Dictionary]) -> Shutters:
	if _shutter_mesh == null:
		_shutter_mesh = BoxMesh.new()
		_shutter_mesh.material = ShopMaterials.shutter()
	var lintel := (shops[0]["at"] as Transform3D).origin + Vector3.UP * OPENING.y
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _shutter_mesh
	multimesh.instance_count = shops.size()
	for i in shops.size():
		multimesh.set_instance_transform(i, Transform3D(Basis(), -lintel)
			* (shops[i]["at"] as Transform3D) * Transform3D(
				Basis.from_scale(Vector3(OPENING.x + 0.1, OPENING.y, 0.05)),
				Vector3(0.0, OPENING.y * 0.5, 0.1)))
	var node := Shutters.new()
	node.name = "Shutters"
	node.position = lintel
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 140.0
	return node
