extends Node3D
## Pobla el distrito con tráfico civil y peatones al arrancar.
## Mantiene un número fijo de cada entidad, usa la cuadrícula compartida de
## city_config.gd y las recicla cuando salen de rango. Las posiciones iniciales
## se quedan en el núcleo 4 × 3, que es la parte que district_builder.gd
## construye siempre. El streaming se encarga de la ciudad exterior.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const StreetDestruction := preload("res://scripts/world/street_destruction.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const DistrictEconomy := preload("res://scripts/world/district_economy.gd")
const PEDESTRIAN_SCENE := preload("res://scenes/pedestrian/pedestrian.tscn")
const VehicleCliScript := preload("res://scripts/vehicle/vehicle_cli.gd")
const TrafficFleetScript := preload("res://scripts/traffic/traffic_fleet.gd")
const OuterTrafficLights := preload("res://scripts/world/outer_traffic_light_grid.gd")

## Mezcla de clases: mayoría de sedanes, con SUV, deportivos y camiones.
const TRAFFIC_MIX: Array[String] = [
	"sedan", "sedan", "suv", "sports", "truck",
	"sedan", "suv", "sports", "truck", "sedan"]

## Reparto inicial: mayoría en el núcleo (centro) y una muestra por barrio.
const TRAFFIC_PLAN: Array[StringName] = [
	&"centro", &"centro", &"centro", &"centro", &"centro", &"centro",
	&"residencial", &"residencial", &"industrial", &"puerto"]

const TRAFFIC_COUNT := 10
const PEDESTRIAN_COUNT := 24

## Margen de calle más allá de la última manzana del núcleo y desvío lateral
## para no aparecer sobre la línea central.
const STREET_MARGIN := 20.0
const LANE_JITTER := 2.0
## Recorrido de la acera a lo largo de cada lado: 1,5 m antes de la esquina,
## para no aparecer sobre las farolas de LAMP_INSET.
const SIDEWALK_INSET := 1.5
## Margen de seguridad alrededor de la lámina del puerto y reintentos.
const HARBOR_MARGIN := 4.0
const SPAWN_ATTEMPTS := 8

var _rng := RandomNumberGenerator.new()
## RNG independientes: reparto por barrio y posiciones exteriores no deben
## desplazar la secuencia de peatones del _rng original.
var _traffic_rng := RandomNumberGenerator.new()
var _economy_rng := RandomNumberGenerator.new()


func _ready() -> void:
	AiScheduler.install(get_tree())
	_rng.seed = 987654321
	_traffic_rng.seed = 20261205
	_economy_rng.seed = 20261205
	_spawn_traffic()
	_spawn_pedestrians()
	StreetDestruction.populate(self)
	_mount_vehicle_cli()
	_mount_traffic_fleet()
	# Tras la flota: así enlazan el registro de prioridad de emergencias.
	add_child(OuterTrafficLights.new())


## Arranque diferido de la CLI de vehículos: el jugador y los sedanes ya
## estarán en el árbol cuando corra `call_deferred`.
func _mount_vehicle_cli() -> void:
	var cli := VehicleCliScript.new()
	cli.name = "VehicleCli"
	add_child(cli)
	cli.apply_deferred_startup()


## Índice de líderes de carril del tráfico, creado una sola vez al arrancar.
func _mount_traffic_fleet() -> void:
	var fleet := TrafficFleetScript.new()
	fleet.name = "TrafficFleet"
	fleet.add_to_group("traffic_fleet")
	add_child(fleet)
	for light in get_tree().get_nodes_in_group("traffic_lights"):
		if light.has_method("bind_preemption_registry"):
			light.call("bind_preemption_registry", fleet.call("approach_registry"))


func _spawn_traffic() -> void:
	var report := {}
	for i in TRAFFIC_COUNT:
		# Las dos llamadas al _rng original se conservan en orden para no
		# alterar la secuencia determinista de los peatones.
		var core := _random_street_position()
		var yaw := _random_cardinal_yaw()
		var hood: StringName = TRAFFIC_PLAN[i % TRAFFIC_PLAN.size()]
		var pos := core if hood == &"centro" else _neighborhood_position(hood)
		var model := DistrictEconomy.pick_model(hood, _economy_rng.randf())
		if model.is_empty():
			model = TRAFFIC_MIX[i % TRAFFIC_MIX.size()]
		var finish := DistrictEconomy.finish_factor(hood)
		var vehicle := TrafficFactory.create(model, finish)
		vehicle.position = pos + Vector3(0.0, 1.0, 0.0)
		vehicle.rotation = Vector3(0.0, yaw, 0.0)
		vehicle.set_meta("neighborhood", hood)
		add_child(vehicle)
		var key := "%s:%s" % [String(hood), model]
		report[key] = int(report.get(key, 0)) + 1
	print("[LIBERTY] tráfico: %s" % str(report))


## Posición sobre una calle que bordea una manzana del barrio pedido.
func _neighborhood_position(neighborhood: StringName) -> Vector3:
	for _attempt in 64:
		var col := _traffic_rng.randi_range(CityConfig.COLS_MIN, CityConfig.COLS_MAX)
		var row := _traffic_rng.randi_range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX)
		if CityConfig.neighborhood(col, row) != neighborhood \
				or CityConfig.is_harbor(col, row):
			continue
		var center := CityConfig.block_center(col, row)
		var along := _traffic_rng.randf_range(
			-CityConfig.BLOCK_SIZE * 0.5, CityConfig.BLOCK_SIZE * 0.5)
		var side := CityConfig.PITCH * 0.5 \
			* (1.0 if _traffic_rng.randf() < 0.5 else -1.0)
		var pos: Vector3
		if _traffic_rng.randf() < 0.5:
			pos = Vector3(center.x + side, 0.0, center.z + along)
		else:
			pos = Vector3(center.x + along, 0.0, center.z + side)
		pos.x += _traffic_rng.randf_range(-LANE_JITTER, LANE_JITTER)
		pos.z += _traffic_rng.randf_range(-LANE_JITTER, LANE_JITTER)
		if not _over_harbor_water(pos):
			return pos
	return Vector3(CityConfig.STREET_X0, 0.0, CityConfig.STREET_Z0)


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
	return fallback + Vector3(0.0, 0.0, -FacadeAnchors.SIDEWALK_LINE)


func _sidewalk_candidate() -> Vector3:
	# Elegir una manzana del núcleo y una posición en el perímetro de la acera.
	var col := _rng.randi_range(CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX)
	var row := _rng.randi_range(CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX)
	var center := CityConfig.block_center(col, row)
	center.y = CityConfig.SIDEWALK_HEIGHT
	var side := _rng.randi_range(0, 3)
	# La línea normal queda en la acera libre, fuera de cualquier huella de solar.
	var half := CityConfig.BLOCK_SIZE * 0.5 - SIDEWALK_INSET
	match side:
		0:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, -FacadeAnchors.SIDEWALK_LINE)
		1:
			return center + Vector3(_rng.randf_range(-half, half), 0.0, FacadeAnchors.SIDEWALK_LINE)
		2:
			return center + Vector3(-FacadeAnchors.SIDEWALK_LINE, 0.0, _rng.randf_range(-half, half))
		_:
			return center + Vector3(FacadeAnchors.SIDEWALK_LINE, 0.0, _rng.randf_range(-half, half))


## La bahía del puerto no tiene suelo: ni coches ni peatones deben aparecer
## sobre ella, con margen para no quedar al borde de la lámina.
func _over_harbor_water(position3: Vector3) -> bool:
	return position3.x >= CityConfig.HARBOR_WATER_X - HARBOR_MARGIN \
		and position3.x <= CityConfig.HARBOR_MAX_X + HARBOR_MARGIN \
		and absf(position3.z) <= CityConfig.HARBOR_HALF_Z + HARBOR_MARGIN


func _random_cardinal_yaw() -> float:
	var yaws: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	return yaws[_rng.randi_range(0, 3)]
