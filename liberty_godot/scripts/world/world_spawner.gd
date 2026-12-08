extends Node3D
## Pobla el distrito con tráfico civil y peatones al arrancar.
## Mantiene un número fijo de cada entidad, usa la cuadrícula compartida de
## city_config.gd y las recicla cuando salen de rango. Las posiciones iniciales
## se quedan en el núcleo 4 × 3, que es la parte que district_builder.gd
## construye siempre; el streaming se encarga de la ciudad exterior.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const StreetDestruction := preload("res://scripts/world/street_destruction.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const PEDESTRIAN_SCENE := preload("res://scenes/pedestrian/pedestrian.tscn")

## Mezcla de clases: mayoría de sedanes, con SUV, deportivos y camiones.
const TRAFFIC_MIX: Array[String] = [
	"sedan", "sedan", "suv", "sports", "truck",
	"sedan", "suv", "sports", "truck", "sedan"]

const TRAFFIC_COUNT := 10
const PEDESTRIAN_COUNT := 24

## Margen de calle más allá de la última manzana del núcleo y desvío lateral
## para no aparecer sobre la línea central.
const STREET_MARGIN := 20.0
const LANE_JITTER := 2.0
## Distancia de la acera al borde de la manzana.
const SIDEWALK_INSET := 1.5
## Margen de seguridad alrededor de la lámina del puerto y reintentos.
const HARBOR_MARGIN := 4.0
const SPAWN_ATTEMPTS := 8

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 987654321
	_spawn_traffic()
	_spawn_pedestrians()
	StreetDestruction.populate(self)


func _spawn_traffic() -> void:
	for i in TRAFFIC_COUNT:
		var vehicle := TrafficFactory.create(TRAFFIC_MIX[i % TRAFFIC_MIX.size()])
		var pos := _random_street_position()
		vehicle.position = pos + Vector3(0.0, 1.0, 0.0)
		vehicle.rotation = Vector3(0.0, _random_cardinal_yaw(), 0.0)
		add_child(vehicle)


func _spawn_pedestrians() -> void:
	for i in PEDESTRIAN_COUNT:
		var ped := PEDESTRIAN_SCENE.instantiate()
		var pos := _random_sidewalk_position()
		ped.position = pos + Vector3(0.0, 1.0, 0.0)
		add_child(ped)
		_attach_roles(ped)


## Cada peatón civil recibe un arquetipo (civil, curioso o pandillero) y unos
## rasgos de personalidad con percepción propia.
func _attach_roles(ped: Node) -> void:
	var roles := Node.new()
	roles.name = "Roles"
	roles.set_script(load("res://scripts/pedestrian/pedestrian_roles.gd"))
	ped.add_child(roles)
	var traits := Node.new()
	traits.name = "Traits"
	traits.set_script(load("res://scripts/pedestrian/pedestrian_traits.gd"))
	ped.add_child(traits)


## Calles del núcleo, derivadas de los índices de city_config.gd.
func _core_streets(origin: float, first_index: int, last_index: int) -> Array[float]:
	var out: Array[float] = []
	for index in range(first_index, last_index + 1):
		out.append(origin + float(index) * CityConfig.PITCH)
	return out


func _random_street_position() -> Vector3:
	for _attempt in SPAWN_ATTEMPTS:
		var candidate := _street_candidate()
		if not _over_harbor_water(candidate):
			return candidate
	# Respaldo: esquina suroeste del núcleo, siempre sobre asfalto seco.
	return Vector3(CityConfig.STREET_X0, 0.0, CityConfig.STREET_Z0)


func _street_candidate() -> Vector3:
	var x_streets := _core_streets(CityConfig.STREET_X0,
		CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX + 1)
	var z_streets := _core_streets(CityConfig.STREET_Z0,
		CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX + 1)
	# Elegir una calle (x fijo, z variable) o (z fijo, x variable).
	if _rng.randf() < 0.5:
		var sx: float = x_streets[_rng.randi_range(0, x_streets.size() - 1)]
		var z := _rng.randf_range(z_streets.front() - STREET_MARGIN,
			z_streets.back() + STREET_MARGIN)
		return Vector3(sx + _rng.randf_range(-LANE_JITTER, LANE_JITTER), 0.0, z)
	else:
		var sz: float = z_streets[_rng.randi_range(0, z_streets.size() - 1)]
		var x := _rng.randf_range(x_streets.front() - STREET_MARGIN,
			x_streets.back() + STREET_MARGIN)
		return Vector3(x, 0.0, sz + _rng.randf_range(-LANE_JITTER, LANE_JITTER))


func _random_sidewalk_position() -> Vector3:
	for _attempt in SPAWN_ATTEMPTS:
		var candidate := _sidewalk_candidate()
		if not _over_harbor_water(candidate):
			return candidate
	# Respaldo: acera sur de la primera manzana del núcleo.
	var fallback := CityConfig.block_center(
		CityConfig.CORE_COL_MIN, CityConfig.CORE_ROW_MIN)
	fallback.y = CityConfig.SIDEWALK_HEIGHT
	return fallback + Vector3(0.0, 0.0,
		-CityConfig.BLOCK_SIZE * 0.5 + SIDEWALK_INSET)


func _sidewalk_candidate() -> Vector3:
	# Elegir una manzana del núcleo y una posición en el perímetro de la acera.
	var col := _rng.randi_range(CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX)
	var row := _rng.randi_range(CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX)
	var center := CityConfig.block_center(col, row)
	center.y = CityConfig.SIDEWALK_HEIGHT
	var side := _rng.randi_range(0, 3)
	var half := CityConfig.BLOCK_SIZE * 0.5 - SIDEWALK_INSET
	match side:
		0:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, -half)
		1:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, half)
		2:
			return center + Vector3(-half, 0.0, _rng.randf_range(-half, half))
		_:
			return center + Vector3(half, 0.0, _rng.randf_range(-half, half))


## La bahía del puerto no tiene suelo: ni coches ni peatones deben aparecer
## sobre ella, con margen para no quedar al borde de la lámina.
func _over_harbor_water(position3: Vector3) -> bool:
	return position3.x >= CityConfig.HARBOR_WATER_X - HARBOR_MARGIN \
		and position3.x <= CityConfig.HARBOR_MAX_X + HARBOR_MARGIN \
		and absf(position3.z) <= CityConfig.HARBOR_HALF_Z + HARBOR_MARGIN


func _random_cardinal_yaw() -> float:
	var yaws: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	return yaws[_rng.randi_range(0, 3)]
