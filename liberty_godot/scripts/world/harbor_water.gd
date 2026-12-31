extends Node3D
## Agua de El Rejón y del Río Bravo: vehículos que flotan, se inundan y se hunden, y el
## jugador que nada. La lámina y el fondo los dibuja el corredor (water_forge.gd).
## Grupo: "harbor_water". Se instancia con new() y add_child().

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const GroundGate := preload("res://scripts/world/ground_gate.gd")
const VehicleWater := preload("res://scripts/world/harbor_vehicle_water.gd")

## Plazas para vehículos en el agua, creadas al montar para no asignar en partida.
const MAX_VEHICLES := 12
## La entrada se busca cada pocos cuadros: a 60 Hz son 15 revisiones por segundo.
const SCAN_STRIDE := 4
## El coche entra cuando su origen baja hasta esta altura sobre el nivel.
const ENTRY_ABOVE := 0.3
const FLOAT_DURATION := 4.0
const SINK_LIFETIME := 10.0
const SINK_SPEED := -2.5
## Orilla seca por volumen: la línea en planta donde se deja a quien sale del agua.
const DAM_SHORE_X := -478.0
const RIVER_SOUTH_Z := -4688.0
const RIVER_NORTH_Z := -4832.0

var _slots: Array[VehicleWater] = []
var _player: Node3D = null
## Reloj de las olas.
var _time := 0.0
var _tick := 0


func _ready() -> void:
	add_to_group(&"harbor_water")
	for i in MAX_VEHICLES:
		var slot := VehicleWater.new()
		slot.foam = VehicleWater.build_foam()
		add_child(slot.foam)
		_slots.append(slot)


func _physics_process(delta: float) -> void:
	_time += delta
	_tick += 1
	if _tick % SCAN_STRIDE == 0:
		_scan_entries()
	for slot in _slots:
		if slot.busy:
			_advance(slot, delta)
	_update_player()


func _exit_tree() -> void:
	for slot in _slots:
		slot.clear()
	_player = null


func _scan_entries() -> void:
	for vehicle in AiScheduler.nodes(&"vehicles"):
		if not is_instance_valid(vehicle) or not (vehicle is RigidBody3D):
			continue
		var volume := _entry_volume(vehicle.global_position)
		if volume < 0 or _slot_of(vehicle) != null:
			continue
		var free := _free_slot()
		if free == null:
			return
		free.enter(vehicle, volume)


## Volumen en el que acaba de meterse un punto, o -1. Las cubiertas de los puentes quedan
## muy por encima del nivel, así que la altura basta para excluirlas.
func _entry_volume(at: Vector3) -> int:
	var volume := CorridorMap.water_at(at.x, at.z)
	return volume if at.y < HarborWaveSolver.rest_level(volume) + ENTRY_ABOVE else -1


func _slot_of(vehicle: Object) -> VehicleWater:
	for slot in _slots:
		if slot.busy and slot.vehicle == vehicle:
			return slot
	return null


func _free_slot() -> VehicleWater:
	for slot in _slots:
		if not slot.busy:
			return slot
	return null


func _advance(slot: VehicleWater, delta: float) -> void:
	if not is_instance_valid(slot.vehicle):
		slot.clear()
		return
	if slot.sunk >= 0.0:
		_keep_sinking(slot, delta)
		return
	var at := slot.vehicle.global_position
	if CorridorMap.water_at(at.x, at.z) != slot.volume:
		slot.release()
		return
	slot.time += delta
	# Con las ruedas en el fondo está vadeando: ni pierde el tiempo de flote ni se hunde.
	if not slot.is_wading():
		slot.afloat += delta
	if slot.afloat >= FLOAT_DURATION:
		slot.sunk = 0.0
		_sink(slot.vehicle)
		return
	slot.float_step(delta, _time, slot.afloat / FLOAT_DURATION)


func _keep_sinking(slot: VehicleWater, delta: float) -> void:
	slot.sunk += delta
	if slot.sunk < SINK_LIFETIME:
		slot.sink_step(delta, _time)
		return
	var vehicle := slot.vehicle
	slot.clear()
	# Si seguía conducido hay que expulsar al jugador antes de borrarlo: si no, queda
	# encerrado en un nodo libre.
	if vehicle.is_in_group(&"player_vehicle"):
		GlobalSignals.emit_vehicle_sunk(vehicle)
	vehicle.queue_free.call_deferred()


## Hundimiento: sin colisión, con gravedad y velocidad descendente.
func _sink(vehicle: RigidBody3D) -> void:
	vehicle.collision_layer = 0
	vehicle.collision_mask = 0
	vehicle.gravity_scale = 1.0
	vehicle.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	vehicle.linear_damp = 0.0
	vehicle.angular_damp = 0.6
	vehicle.linear_velocity = Vector3(0.0, SINK_SPEED, 0.0)
	vehicle.angular_velocity = Vector3.ZERO


func _update_player() -> void:
	var player := _find_player()
	if player == null:
		return
	_set_swimming(player, is_in_water(player) and not GlobalSignals.is_player_dead)


func _find_player() -> Node3D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	return _player


func _is_swimming(player: Node) -> bool:
	return player.has_method(&"is_swimming") and bool(player.call(&"is_swimming"))


func _set_swimming(player: Node, value: bool) -> void:
	if player.has_method(&"is_swimming") and _is_swimming(player) != value:
		player.set(&"swimming", value)


func is_in_water(node: Node3D) -> bool:
	if not is_instance_valid(node):
		return false
	var at := node.global_position
	var volume := CorridorMap.water_at(at.x, at.z)
	return volume >= 0 and at.y <= HarborWaveSolver.sample_water_height(at.x, at.z, _time, volume)


## Segundos desde que el vehículo tocó el agua, o -1 si está en seco.
func floating_time(vehicle: Node3D) -> float:
	var slot := _slot_of(vehicle)
	return slot.time if slot != null else -1.0


func is_sunk(vehicle: Node3D) -> bool:
	var slot := _slot_of(vehicle)
	return slot != null and slot.sunk >= 0.0


func sunk_count() -> int:
	var total := 0
	for slot in _slots:
		if slot.busy and slot.sunk >= 0.0 and is_instance_valid(slot.vehicle):
			total += 1
	return total


func is_player_swimming() -> bool:
	var player := _find_player()
	return player != null and _is_swimming(player)


## Punto seco más cercano a quien está en el agua de un volumen.
static func shore_of(at: Vector3, volume: int) -> Vector3:
	var rect: Rect2 = CorridorMap.WATER_RECT[volume]
	if volume == CorridorMap.EL_REJON:
		return Vector3(DAM_SHORE_X, 1.0, clampf(at.z, rect.position.y + 60.0, rect.end.y - 30.0))
	var south := at.z > rect.get_center().y
	return Vector3(at.x, 1.0, RIVER_SOUTH_Z if south else RIVER_NORTH_Z)


## Saca al jugador del agua y lo deja en la orilla más cercana.
func return_to_shore(player: Node3D) -> bool:
	if not is_instance_valid(player):
		return false
	var volume := CorridorMap.water_at(player.global_position.x, player.global_position.z)
	if volume < 0:
		return false
	var shore := shore_of(player.global_position, volume)
	GroundGate.solid(get_tree(), shore)
	player.global_position = shore
	_set_swimming(player, false)
	return true
