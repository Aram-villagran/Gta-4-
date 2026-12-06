extends Node3D
## Vía férrea elevada sobre la calle z = -25, con tablero, pilares, dos
## estaciones y un tren de dos vagones. La geometría se construye en _ready;
## el servicio usa acumuladores de delta y funciona en headless. setup()
## desplaza todo el conjunto sin reconstruirlo.
const TRACK_Z := -25.0
const DECK_Y := 9.0
const DECK_WIDTH := 5.0
const DECK_THICKNESS := 0.4
const TRACK_START_X := -240.0
const TRACK_END_X := 240.0
const TRACK_LENGTH := TRACK_END_X - TRACK_START_X
const PILLAR_SPACING := 40.0
const RAIL_HEIGHT := 0.2
const SIDEWALK_Y := 0.18
const STATION_X: Array[float] = [-120.0, 120.0]
const PLATFORM_LENGTH := 16.0
const PLATFORM_WIDTH := 2.6
const PLATFORM_Z := TRACK_Z + DECK_WIDTH * 0.5 + PLATFORM_WIDTH * 0.5
const STAIR_LENGTH := 18.0
const STAIR_STEPS := 30
const STAIR_WIDTH := 1.6
const CAR_LENGTH := 10.0
const CAR_WIDTH := 3.4
const CAR_HEIGHT := 3.0
const CAR_GAP := 0.4
const CAR_CENTER_Y := DECK_Y + RAIL_HEIGHT + CAR_HEIGHT * 0.5
const ROOF_Y := CAR_CENTER_Y + CAR_HEIGHT * 0.5
const TRAIN_HALF_LENGTH := CAR_LENGTH + CAR_GAP * 0.5
const TRAIN_SPEED := 14.0
const CYCLE_SECONDS := 45.0
var _deck_material: StandardMaterial3D
var _concrete_material: StandardMaterial3D
var _steel_material: StandardMaterial3D
var _yellow_material: StandardMaterial3D
var _train_material: StandardMaterial3D
var _window_material: StandardMaterial3D
var _train: Node3D = null
var _cars: Array[Node3D] = []
var _train_x := 0.0
var _cycle_timer := CYCLE_SECONDS - 2.0
func _ready() -> void:
	add_to_group("elevated_train")
	_build_materials()
	_build_deck()
	_build_pillars()
	_build_rails()
	for station_x in STATION_X:
		_build_station(station_x)
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	# El ancla desplaza la infraestructura completa; la geometría local no cambia.
	position = anchor
func _process(_delta: float) -> void:
	# Limpieza defensiva si otro sistema liberó el tren o alguno de sus vagones.
	if _train != null and not is_instance_valid(_train):
		_train = null
		_cars.clear()
	elif _train != null:
		for i in range(_cars.size() - 1, -1, -1):
			if not is_instance_valid(_cars[i]):
				_cars.remove_at(i)
func _physics_process(delta: float) -> void:
	# Ciclo continuo de 45 s: el tren sale a los 2 s y luego cada ciclo.
	_cycle_timer += delta
	if train_present():
		_train_x += TRAIN_SPEED * delta
		_train.position.x = _train_x
		if _train_x - TRAIN_HALF_LENGTH >= TRACK_END_X:
			_recycle_train()
	elif _cycle_timer >= CYCLE_SECONDS:
		spawn_train_now()

## API pública ---------------------------------------------------------------
func spawn_train_now() -> Node3D:
	if train_present():
		return _train
	if _train_material == null:
		_build_materials()
	_cars.clear()
	var train := Node3D.new()
	train.name = "ElevatedTrain"
	for i in 2:
		var car := _create_car(i)
		train.add_child(car)
		_cars.append(car)
	_train_x = TRACK_START_X + TRAIN_HALF_LENGTH
	train.position.x = _train_x
	_train = train
	add_child(train)
	_cycle_timer = 0.0
	return train
func train_present() -> bool:
	return _train != null and is_instance_valid(_train)
func train() -> Node:
	return _train if train_present() else null
func train_speed() -> float:
	return TRAIN_SPEED
func ride_y() -> float:
	return global_transform.origin.y + ROOF_Y
func train_cycle_seconds() -> float:
	return CYCLE_SECONDS
func station_count() -> int:
	return STATION_X.size()
func seconds_until_train() -> float:
	if train_present():
		return 0.0
	return maxf(0.0, CYCLE_SECONDS - _cycle_timer)

## Volumen global del tablero y las vías, útil para consultas de rango.
func track_bounds() -> AABB:
	return AABB(global_transform.origin + Vector3(TRACK_START_X,
		DECK_Y - DECK_THICKNESS, TRACK_Z - DECK_WIDTH * 0.5),
		Vector3(TRACK_LENGTH, ROOF_Y - DECK_Y + DECK_THICKNESS, DECK_WIDTH))

## Sube al jugador al techo del vagón más cercano si está a menos de 12 m.
func board(player) -> bool:
	if player == null or not is_instance_valid(player) or not (player is Node3D):
		return false
	var node := player as Node3D
	var car := _nearest_car(node.global_position)
	if car == null:
		return false
	# Centro del vagón + media altura del techo + holgura de la cápsula (0.95).
	node.global_position = car.global_position + Vector3(0.0, 2.45, 0.0)
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO
	return true

## Comprueba que el jugador está sobre el techo de algún vagón.
func is_on_roof(player) -> bool:
	if player == null or not is_instance_valid(player) or not (player is Node3D):
		return false
	var point := (player as Node3D).global_position
	for car in _cars:
		if not is_instance_valid(car):
			continue
		var center := car.global_position
		var inside := absf(point.x - center.x) <= CAR_LENGTH * 0.5 + 0.8 \
			and absf(point.z - center.z) <= CAR_WIDTH * 0.5 + 0.8
		var above := point.y - (center.y + CAR_HEIGHT * 0.5)
		if inside and above >= -0.35 and above < 2.5:
			return true
	return false
func _exit_tree() -> void:
	_cars.clear()
	if _train != null and is_instance_valid(_train):
		_train.queue_free()
	_train = null

## Construcción de la vía ----------------------------------------------------
func _build_materials() -> void:
	_deck_material = _material(Color(0.16, 0.17, 0.18), 0.45, 0.7)
	_concrete_material = _material(Color(0.58, 0.57, 0.53), 0.0, 0.9)
	_steel_material = _material(Color(0.42, 0.44, 0.46), 0.85, 0.3)
	_yellow_material = _material(Color(0.95, 0.72, 0.08), 0.0, 0.5,
		Color(0.95, 0.62, 0.05), 1.4)
	_train_material = _material(Color(0.20, 0.22, 0.24), 0.6, 0.4)
	_window_material = _material(Color(0.04, 0.09, 0.13), 0.8, 0.15)
func _build_deck() -> void:
	_static_box(Vector3(TRACK_LENGTH, DECK_THICKNESS, DECK_WIDTH),
		Vector3(0.0, DECK_Y - DECK_THICKNESS * 0.5, TRACK_Z), _deck_material)
	for side in [-1.0, 1.0]:
		var edge_z: float = TRACK_Z + float(side) * (DECK_WIDTH * 0.5 - 0.15)
		_mesh_box(Vector3(TRACK_LENGTH, 0.06, 0.18),
			Vector3(0.0, DECK_Y + 0.03, edge_z), _yellow_material)
func _build_pillars() -> void:
	var height := DECK_Y - DECK_THICKNESS
	var x := TRACK_START_X
	while x <= TRACK_END_X:
		_static_box(Vector3(1.2, height, 1.2),
			Vector3(x, height * 0.5, TRACK_Z), _concrete_material)
		x += PILLAR_SPACING
func _build_rails() -> void:
	# Dos carriles y barandillas visuales bajas en ambos bordes del tablero.
	for side in [-1.0, 1.0]:
		var rail_z: float = TRACK_Z + float(side) * (DECK_WIDTH * 0.5 - 0.12)
		_mesh_box(Vector3(TRACK_LENGTH, RAIL_HEIGHT, 0.14),
			Vector3(0.0, DECK_Y + RAIL_HEIGHT * 0.5,
			TRACK_Z + float(side) * 0.75), _steel_material)
		_mesh_box(Vector3(TRACK_LENGTH, 0.08, 0.08),
			Vector3(0.0, DECK_Y + 1.0, rail_z), _steel_material)
		_mesh_box(Vector3(TRACK_LENGTH, 0.06, 0.06),
			Vector3(0.0, DECK_Y + 0.5, rail_z), _steel_material)
func _build_station(station_x: float) -> void:
	_static_box(Vector3(PLATFORM_LENGTH, 0.3, PLATFORM_WIDTH),
		Vector3(station_x, DECK_Y - 0.15, PLATFORM_Z), _concrete_material)
	_mesh_box(Vector3(PLATFORM_LENGTH, 0.06, 0.16),
		Vector3(station_x, DECK_Y + 0.03,
		TRACK_Z + DECK_WIDTH * 0.5 + 0.08), _yellow_material)
	var booth_x := station_x + 4.5
	_static_box(Vector3(2.2, 2.4, 1.8),
		Vector3(booth_x, DECK_Y + 1.2, PLATFORM_Z), _train_material)
	_mesh_box(Vector3(2.6, 0.15, 2.2),
		Vector3(booth_x, DECK_Y + 2.475, PLATFORM_Z), _deck_material)
	_mesh_box(Vector3(0.12, 3.0, 0.12),
		Vector3(station_x - 5.0, DECK_Y + 1.5, PLATFORM_Z), _steel_material)
	_mesh_box(Vector3(0.36, 0.36, 0.36),
		Vector3(station_x - 5.0, DECK_Y + 3.1, PLATFORM_Z), _yellow_material)
	var light := OmniLight3D.new()
	light.position = Vector3(station_x - 5.0, DECK_Y + 3.1, PLATFORM_Z)
	light.light_color = Color(1.0, 0.68, 0.22)
	light.light_energy = 2.4
	light.omni_range = 10.0
	light.shadow_enabled = false
	add_child(light)
	var direction := 1.0 if station_x > 0.0 else -1.0
	_build_stairs(station_x + direction * PLATFORM_LENGTH * 0.5, direction)
func _build_stairs(start_x: float, direction: float) -> void:
	var drop := DECK_Y - SIDEWALK_Y
	var rise := drop / float(STAIR_STEPS)
	var run := STAIR_LENGTH / float(STAIR_STEPS)
	for i in STAIR_STEPS:
		_mesh_box(Vector3(run, rise, STAIR_WIDTH),
			Vector3(start_x + direction * run * (float(i) + 0.5),
			DECK_Y - rise * (float(i) + 0.5), PLATFORM_Z), _concrete_material)
	# Rampa invisible bajo los peldaños: colisión continua y transitable.
	var slope := sqrt(STAIR_LENGTH * STAIR_LENGTH + drop * drop)
	var body := StaticBody3D.new()
	body.position = Vector3(start_x + direction * STAIR_LENGTH * 0.5,
		(DECK_Y + SIDEWALK_Y) * 0.5 - 0.135, PLATFORM_Z)
	body.rotation.z = -direction * atan2(drop, STAIR_LENGTH)
	var shape := BoxShape3D.new()
	shape.size = Vector3(slope, 0.3, STAIR_WIDTH)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

## Tren ----------------------------------------------------------------------
func _create_car(index: int) -> AnimatableBody3D:
	var car := AnimatableBody3D.new()
	car.sync_to_physics = true
	# Capas 1 + 2: el jugador (máscara 1) camina por el techo y los vehículos
	# también colisionan con el tren.
	car.collision_layer = 3
	car.collision_mask = 3
	car.position = Vector3((float(index) - 0.5) * (CAR_LENGTH + CAR_GAP),
		CAR_CENTER_Y, TRACK_Z)
	var shape := BoxShape3D.new()
	shape.size = Vector3(CAR_LENGTH, CAR_HEIGHT, CAR_WIDTH)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	car.add_child(collision)
	_mesh_box(Vector3(CAR_LENGTH, CAR_HEIGHT, CAR_WIDTH), Vector3.ZERO,
		_train_material, car)
	_mesh_box(Vector3(CAR_LENGTH - 0.6, 0.9, CAR_WIDTH + 0.06),
		Vector3(0.0, 0.35, 0.0), _window_material, car)
	return car
func _recycle_train() -> void:
	if _train != null and is_instance_valid(_train):
		_train.queue_free()
	_train = null
	_cars.clear()
func _nearest_car(point: Vector3) -> Node3D:
	var best: Node3D = null
	var best_distance := 144.0
	for car in _cars:
		if not is_instance_valid(car):
			continue
		var distance := point.distance_squared_to(car.global_position)
		if distance < best_distance:
			best_distance = distance
			best = car
	return best

## Utilidades ----------------------------------------------------------------
func _material(color: Color, metallic: float, roughness: float,
		emission := Color(0.0, 0.0, 0.0), energy := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = energy
	return material
func _mesh_box(size: Vector3, center: Vector3, material: StandardMaterial3D,
		parent: Node3D = null) -> void:
	var host: Node3D = self if parent == null else parent
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	mesh.position = center
	host.add_child(mesh)
func _static_box(size: Vector3, center: Vector3,
		material: StandardMaterial3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_mesh_box(size, Vector3.ZERO, material, body)
	add_child(body)
