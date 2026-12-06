extends Node3D
## Puesto de control policial que corta una calle con dos patrullas cruzadas.
## Quien lo instancia fija global_position y rotation.y; su -Z apunta hacia el
## jugador que llega, así que los oficiales quedan detrás de los coches.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const SpikeStrip := preload("res://scripts/world/spike_strip.gd")
const OFFICER_SCENE := preload("res://scenes/police/police_officer.tscn")

const POLICE_BLUE := Color(0.05, 0.12, 0.42)
const CRUISER_OFFSET_X := 2.3
# Altura de reposo de un sedán de la fábrica (suspensión + radio de rueda).
const CRUISER_REST_HEIGHT := 0.93
const OFFICER_OFFSET_X := 2.0
const OFFICER_OFFSET_Z := 2.6
const OFFICER_HEIGHT := 0.3
const SPIKE_OFFSET_Z := -6.0

var _cruisers: Array = []
var _officers: Array = []


func _ready() -> void:
	add_to_group("roadblocks")
	add_to_group("police")
	_spawn_cruisers()
	_spawn_officers()
	_place_spike_strip()


func _spawn_cruisers() -> void:
	for side in [-1.0, 1.0]:
		var cruiser: VehicleBody3D = TrafficFactory.create("sedan")
		cruiser.name = "CruiserLeft" if side < 0.0 else "CruiserRight"
		# Congelado en el sitio: es una barrera, no tráfico circulando.
		cruiser.freeze = true
		cruiser.set_physics_process(false)
		cruiser.position = Vector3(CRUISER_OFFSET_X * side,
			CRUISER_REST_HEIGHT, 0.0)
		cruiser.rotation.y = PI * 0.5
		add_child(cruiser)
		# El _ready del vehículo lo registra como tráfico; se corrige después.
		cruiser.remove_from_group("traffic")
		cruiser.add_to_group("police")
		_paint_police_blue(cruiser)
		_cruisers.append(cruiser)


func _paint_police_blue(cruiser: VehicleBody3D) -> void:
	var chassis := cruiser.get_node_or_null("Chassis") as MeshInstance3D
	if chassis == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = POLICE_BLUE
	material.metallic = 0.45
	material.roughness = 0.35
	chassis.material_override = material
	# La malla es propia de cada sedán de la fábrica: se tiñe también por dentro.
	var primitive := chassis.mesh as PrimitiveMesh
	if primitive != null:
		primitive.material = material


func _spawn_officers() -> void:
	var player = get_tree().get_first_node_in_group("player")
	for side in [-1.0, 1.0]:
		var officer = OFFICER_SCENE.instantiate()
		officer.name = "OfficerLeft" if side < 0.0 else "OfficerRight"
		officer.position = Vector3(OFFICER_OFFSET_X * side, OFFICER_HEIGHT,
			OFFICER_OFFSET_Z)
		if player != null and officer.has_method("set_player_target"):
			officer.set_player_target(player)
		# Se añade después de fijar el objetivo: así solo dispara ya en el árbol.
		add_child(officer)
		_officers.append(officer)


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
