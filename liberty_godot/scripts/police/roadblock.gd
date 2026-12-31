extends Node3D
## Puesto de control policial que corta una calle con dos patrullas cruzadas.
## Quien lo instancia fija global_position y rotation.y, y su -Z apunta hacia el
## jugador que llega, así que los oficiales quedan detrás de los coches.
## Se monta escalonado, un paso por cuadro (tira, crear y añadir cada patrulla,
## un oficial y otro): juntos costaban ~70 ms en un solo cuadro. Va por cuadro y
## no por tick de física para que un cuadro lento con varios ticks de recuperación
## no acumule pasos.

const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const PATROL_SCENE := preload("res://scenes/police/police_patrol.tscn")
const SpikeStrip := preload("res://scripts/world/spike_strip.gd")
const Reserve := preload("res://scripts/police/police_reserve.gd")
const OfficerDeployer := preload("res://scripts/police/officer_deployer.gd")

const CRUISER_OFFSET_X := 2.3
# Altura de reposo de la patrulla (suspensión + radio de rueda).
const CRUISER_REST_HEIGHT := 0.9
const OFFICER_OFFSET_X := 2.0
const OFFICER_OFFSET_Z := 2.6
const OFFICER_HEIGHT := 0.3
const SPIKE_OFFSET_Z := -6.0
const STEP_COUNT := 7

## Jurisdicción, se fija antes de entrar al árbol: patrulla y uniforme de &"mx" o &"tx".
var country := &"mx"
var _cruisers: Array = []
var _officers: Array = []
var _built := 0
# Patrulla ya construida que aún espera su paso para entrar al árbol.
var _pending: VehicleBody3D = null


func _ready() -> void:
	add_to_group("roadblocks")
	add_to_group("police")
	_build_next()
	_queue_next()


func _queue_next() -> void:
	if _built < STEP_COUNT and is_inside_tree():
		get_tree().process_frame.connect(_on_step, CONNECT_ONE_SHOT)


func _on_step() -> void:
	if not is_inside_tree():
		return
	_build_next()
	_queue_next()


func _build_next() -> void:
	match _built:
		0: _place_spike_strip()
		1: _pending = _build_cruiser(-1.0)
		2: _add_cruiser()
		3: _pending = _build_cruiser(1.0)
		4: _add_cruiser()
		5: _spawn_officer(-1.0)
		6: _spawn_officer(1.0)
	_built += 1


## Monta en el acto lo que aún falte (pruebas o quien necesite el puesto entero).
func finish_now() -> void:
	if is_inside_tree() and get_tree().process_frame.is_connected(_on_step):
		get_tree().process_frame.disconnect(_on_step)
	while _built < STEP_COUNT:
		_build_next()


func _notification(what: int) -> void:
	# Una patrulla construida que nunca llegó al árbol no la libera nadie más.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_pending) \
			and not _pending.is_inside_tree():
		_pending.free()


func _build_cruiser(side: float) -> VehicleBody3D:
	var cruiser := PATROL_SCENE.instantiate() as VehicleBody3D
	cruiser.set_meta(&"variant", "tx" if country == &"tx" else "")
	cruiser.set_meta(&"country", country)
	cruiser.name = "CruiserLeft" if side < 0.0 else "CruiserRight"
	# Congelado en el sitio: es una barrera, no tráfico circulando.
	cruiser.freeze = true
	cruiser.set_meta(VehicleAccess.SCENERY, true)
	cruiser.position = Vector3(CRUISER_OFFSET_X * side,
		CRUISER_REST_HEIGHT, 0.0)
	cruiser.rotation.y = PI * 0.5
	return cruiser


func _add_cruiser() -> void:
	var cruiser := _pending
	_pending = null
	add_child(cruiser)
	# Godot reactiva el proceso al entrar en el árbol: se apaga después.
	cruiser.set_physics_process(false)
	_cruisers.append(cruiser)


func _spawn_officer(side: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	var officer := OfficerDeployer.spawn_at(self, player, _post(side),
		"OfficerLeft" if side < 0.0 else "OfficerRight")
	officer.set(&"country", country)
	officer.set_meta(Reserve.KIND, &"puesto")  # tras caer espera aquí mismo
	_officers.append(officer)


func _post(side: float) -> Vector3:
	return Vector3(OFFICER_OFFSET_X * side, OFFICER_HEIGHT, OFFICER_OFFSET_Z)


## Sirve para volver a montarse: entero y sin patrullas destruidas.
func usable() -> bool:
	return _built == STEP_COUNT and officer_count() == 2 and cruiser_count() == 2 \
		and not _cruisers.any(func(car: Node) -> bool: return car.is_in_group(&"wrecks"))


## Vuelve de la reserva: los oficiales, sanos y en su puesto.
func revive() -> void:
	var player = get_tree().get_first_node_in_group("player")
	for i in _officers.size():
		Reserve.wake(_officers[i])
		_officers[i].position = _post(-1.0 if i == 0 else 1.0)
		_officers[i].rotation = Vector3.ZERO
		_officers[i].revive(player)


func _place_spike_strip() -> void:
	var strip = SpikeStrip.new()
	strip.name = "SpikeStrip"
	strip.position = Vector3(0.0, 0.0, SPIKE_OFFSET_Z)
	# La tira mide 3.2 m en Z: girada 90° cruza la calle de lado a lado.
	strip.rotation.y = PI * 0.5
	add_child(strip)


func cruiser_count() -> int:
	return _count_valid(_cruisers)


func officer_count() -> int:
	return _count_valid(_officers)


func has_spike_strip() -> bool:
	var strip := get_node_or_null("SpikeStrip")
	return strip != null and strip.is_in_group("spike_strips")


func _count_valid(nodes: Array) -> int:
	var total := 0
	for node in nodes:
		if is_instance_valid(node):
			total += 1
	return total
